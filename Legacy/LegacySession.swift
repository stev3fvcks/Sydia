import Foundation
import SydiaCore

extension Notification.Name {
    static let legacyStoreChanged = Notification.Name("SydiaLegacy.storeChanged")
}

private struct LegacyPersistedState: Codable {
    var sources: [RepositorySource]
    var installed: InstalledPackages
    var changeLog: [ChangeLogEntry]
    var refreshOnLaunch: Bool
    var lastRefresh: Date?
}

/// State and operations for the iOS 12+ legacy client. Uses the synchronous
/// iOS 12-safe `SydiaCore` APIs on background queues and publishes changes on
/// the main thread via `.legacyStoreChanged`.
final class LegacyStore {
    static let shared = LegacyStore()

    private let stateURL: URL
    private let cacheDirectory: URL
    private let profile = ClientProfile.default

    private(set) var sources: [RepositorySource]
    private(set) var installed = InstalledPackages()
    private(set) var changeLog: [ChangeLogEntry] = []
    private(set) var refreshOnLaunch = true
    private(set) var lastRefresh: Date?

    private(set) var catalog = PackageCatalog()
    private(set) var releases: [UUID: ReleaseFile] = [:]
    private(set) var recordCounts: [UUID: Int] = [:]
    private(set) var refreshErrors: [UUID: String] = [:]
    private(set) var refreshingSourceIDs: Set<UUID> = []
    private(set) var isRefreshingAll = false
    private(set) var cacheBytes = 0

    private(set) var queue: [QueueItem] = []
    private(set) var plan: TransactionPlan = .empty
    private(set) var isExecuting = false
    private(set) var executionMessage: String?
    private(set) var executionError: String?

    private var recordsBySource: [UUID: [PackageRecord]] = [:]
    private let workQueue = DispatchQueue(label: "dev.sydia.legacy.store", qos: .userInitiated)

    private lazy var installer: any PackageInstaller = {
        #if targetEnvironment(simulator)
        return SimulatedInstaller()
        #else
        if let detected = SystemInstaller.detect() { return detected }
        return SimulatedInstaller()
        #endif
    }()

    var installerName: String { installer.displayName }
    var installerIsSimulated: Bool { installer.isSimulated }

    private init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("SydiaLegacy", isDirectory: true)
        stateURL = base.appendingPathComponent("state.json")
        cacheDirectory = base.appendingPathComponent("IndexCache", isDirectory: true)
        sources = DefaultSources.make()
    }

    // MARK: - Lifecycle

    func bootstrap() {
        if let data = try? Data(contentsOf: stateURL),
           let saved = try? JSONDecoder().decode(LegacyPersistedState.self, from: data) {
            sources = saved.sources
            installed = saved.installed
            changeLog = saved.changeLog
            refreshOnLaunch = saved.refreshOnLaunch
            lastRefresh = saved.lastRefresh
        }
        let client = RepositoryClient(cacheDirectory: cacheDirectory)
        let cached = client.loadCachedSync()
        let known = Set(sources.map(\.id))
        for result in cached where known.contains(result.sourceID) {
            recordsBySource[result.sourceID] = result.records
            if let release = result.release { releases[result.sourceID] = release }
        }
        rebuildDerivedState()
        cacheBytes = client.cacheSizeSync()
        notify()
        if refreshOnLaunch { refreshAll() }
    }

    private func persist() {
        let state = LegacyPersistedState(
            sources: sources,
            installed: installed,
            changeLog: changeLog,
            refreshOnLaunch: refreshOnLaunch,
            lastRefresh: lastRefresh
        )
        do {
            try FileManager.default.createDirectory(
                at: stateURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            let data = try encoder.encode(state)
            try data.write(to: stateURL, options: .atomic)
        } catch {
            NSLog("SydiaLegacy: failed to persist state: \(error.localizedDescription)")
        }
    }

    private func notify() {
        if Thread.isMainThread {
            NotificationCenter.default.post(name: .legacyStoreChanged, object: nil)
        } else {
            DispatchQueue.main.async { [weak self] in self?.notify() }
        }
    }

    // MARK: - Derived state

    func displayName(for source: RepositorySource) -> String {
        releases[source.id]?.displayName ?? source.label ?? source.host
    }

    func sourceName(for record: PackageRecord) -> String? {
        guard let id = record.sourceID, let source = sources.first(where: { $0.id == id }) else { return nil }
        return displayName(for: source)
    }

    func record(named name: String) -> PackageRecord? {
        catalog.best(named: name) ?? installed[name]?.record
    }

    func installedRecord(named name: String) -> InstalledPackage? { installed[name] }

    func packages(in sourceID: UUID) -> [PackageRecord] {
        PackageCatalog(records: recordsBySource[sourceID] ?? []).allPackages
    }

    func queuedAction(for name: String) -> QueueAction? {
        queue.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }?.action
    }

    private func rebuildDerivedState() {
        var records: [PackageRecord] = []
        var counts: [UUID: Int] = [:]
        for source in sources where source.isEnabled {
            guard let list = recordsBySource[source.id] else { continue }
            records.append(contentsOf: list)
            counts[source.id] = list.count
        }
        catalog = PackageCatalog(
            records: records,
            preferredArchitecture: profile.architectures.first ?? Platform.preferredArchitecture,
            legacyArchitectures: Array(profile.architectures.dropFirst())
        )
        recordCounts = counts
        plan = TransactionPlanner(catalog: catalog).plan(queue: queue, installed: installed)
    }

    // MARK: - Refreshing

    func refreshAll() {
        let targets = sources.filter(\.isEnabled)
        guard !targets.isEmpty, !isRefreshingAll else { return }
        isRefreshingAll = true
        for source in targets { refreshingSourceIDs.insert(source.id) }
        notify()
        let group = DispatchGroup()
        let cacheDirectory = self.cacheDirectory
        let architectures = self.profile.architectures
        for source in targets {
            group.enter()
            workQueue.async { [weak self] in
                let client = RepositoryClient(cacheDirectory: cacheDirectory)
                let result = Result<SourceRefreshResult, Error> {
                    try client.refreshSync(source, architectures: architectures, now: Date())
                }
                let bytes = client.cacheSizeSync()
                DispatchQueue.main.async {
                    guard let self else { group.leave(); return }
                    self.refreshingSourceIDs.remove(source.id)
                    self.applyRefresh(result, for: source)
                    self.cacheBytes = bytes
                    group.leave()
                }
            }
        }
        group.notify(queue: .main) { [weak self] in
            guard let self else { return }
            self.isRefreshingAll = false
            self.lastRefresh = Date()
            self.persist()
            self.notify()
        }
    }

    func refresh(_ source: RepositorySource) {
        guard source.baseURL != nil, !refreshingSourceIDs.contains(source.id) else { return }
        refreshingSourceIDs.insert(source.id)
        notify()
        let cacheDirectory = self.cacheDirectory
        let architectures = self.profile.architectures
        workQueue.async { [weak self] in
            let client = RepositoryClient(cacheDirectory: cacheDirectory)
            let result = Result<SourceRefreshResult, Error> {
                try client.refreshSync(source, architectures: architectures, now: Date())
            }
            let bytes = client.cacheSizeSync()
            DispatchQueue.main.async {
                guard let self else { return }
                self.refreshingSourceIDs.remove(source.id)
                self.applyRefresh(result, for: source)
                self.cacheBytes = bytes
                self.persist()
                self.notify()
            }
        }
    }

    private func applyRefresh(_ result: Result<SourceRefreshResult, Error>, for source: RepositorySource) {
        switch result {
        case .success(let value):
            recordsBySource[source.id] = value.records
            if let release = value.release { releases[source.id] = release }
            refreshErrors[source.id] = nil
            if !value.changes.isEmpty {
                let entries = ChangeLog.entries(for: value, date: value.refreshedAt)
                changeLog.insert(contentsOf: entries, at: 0)
                if changeLog.count > 2000 { changeLog.removeLast(changeLog.count - 2000) }
            }
            lastRefresh = Date()
        case .failure(let error):
            refreshErrors[source.id] = Self.friendlyMessage(for: error)
        }
        rebuildDerivedState()
    }

    static func friendlyMessage(for error: Error) -> String {
        if let repositoryError = error as? RepositoryError {
            return repositoryError.errorDescription ?? "Repository error"
        }
        if let urlError = error as? URLError {
            switch urlError.code {
            case .notConnectedToInternet: return "No internet connection"
            case .timedOut: return "The request timed out"
            case .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed: return "Could not reach the server"
            case .serverCertificateUntrusted, .serverCertificateHasBadDate,
                 .serverCertificateHasUnknownRoot, .secureConnectionFailed:
                return "The server's TLS certificate could not be verified"
            default: return urlError.localizedDescription
            }
        }
        return error.localizedDescription
    }

    // MARK: - Sources

    @discardableResult
    func addSource(from text: String) -> [RepositorySource] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        var candidates = RepositorySource.parse(trimmed)
        if candidates.isEmpty, let normalized = RepositorySource.normalizeURI(trimmed) {
            candidates = [RepositorySource(uri: normalized, suite: "./", label: URL(string: normalized)?.host)]
        }
        var added: [RepositorySource] = []
        for var candidate in candidates {
            guard !sources.contains(where: { $0.isSameRepository(as: candidate) }) else { continue }
            candidate.isBuiltIn = false
            if candidate.label == nil { candidate.label = candidate.host }
            sources.append(candidate)
            added.append(candidate)
        }
        guard !added.isEmpty else { return [] }
        rebuildDerivedState()
        persist()
        notify()
        for source in added { refresh(source) }
        return added
    }

    func removeSource(id: UUID) {
        guard let index = sources.firstIndex(where: { $0.id == id }) else { return }
        sources.remove(at: index)
        recordsBySource[id] = nil
        releases[id] = nil
        refreshErrors[id] = nil
        queue.removeAll { item in
            catalog.best(named: item.name) == nil && installed[item.name] == nil
        }
        rebuildDerivedState()
        persist()
        notify()
        let cacheDirectory = self.cacheDirectory
        workQueue.async {
            let client = RepositoryClient(cacheDirectory: cacheDirectory)
            client.removeCachedSync(sourceID: id)
            let bytes = client.cacheSizeSync()
            DispatchQueue.main.async { [weak self] in self?.cacheBytes = bytes }
        }
    }

    func setSourceEnabled(id: UUID, enabled: Bool) {
        guard let index = sources.firstIndex(where: { $0.id == id }), sources[index].isEnabled != enabled else { return }
        sources[index].isEnabled = enabled
        rebuildDerivedState()
        persist()
        notify()
        if enabled, recordsBySource[id] == nil { refresh(sources[index]) }
    }

    func setRefreshOnLaunch(_ value: Bool) {
        refreshOnLaunch = value
        persist()
    }

    func resetDefaultSources() {
        let defaults = DefaultSources.make()
        let removed = sources.filter { source in
            !defaults.contains(where: { $0.id == source.id && $0.isSameRepository(as: source) })
        }
        sources = defaults
        let cacheDirectory = self.cacheDirectory
        for source in removed {
            recordsBySource[source.id] = nil
            releases[source.id] = nil
            refreshErrors[source.id] = nil
            workQueue.async {
                RepositoryClient(cacheDirectory: cacheDirectory).removeCachedSync(sourceID: source.id)
            }
        }
        rebuildDerivedState()
        persist()
        notify()
        refreshAll()
    }

    // MARK: - Queue / execution

    func toggleQueue(name: String, action: QueueAction) {
        if let index = queue.firstIndex(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
            if queue[index].action == action {
                queue.remove(at: index)
            } else {
                queue[index].action = action
            }
        } else {
            queue.append(QueueItem(name: name, action: action))
        }
        plan = TransactionPlanner(catalog: catalog).plan(queue: queue, installed: installed)
        notify()
    }

    func clearQueue() {
        queue.removeAll()
        plan = TransactionPlanner(catalog: catalog).plan(queue: queue, installed: installed)
        notify()
    }

    func dismissExecution() {
        executionMessage = nil
        executionError = nil
    }

    func confirmQueue(completion: (() -> Void)? = nil) {
        let current = plan
        guard current.isExecutable, !isExecuting else { return }
        executionError = nil
        executionMessage = "Preparing…"
        isExecuting = true
        notify()
        let installer = self.installer
        installer.execute(
            current,
            installed: installed,
            progress: { [weak self] event in
                DispatchQueue.main.async {
                    guard let self else { return }
                    switch event {
                    case .willDownload(let name, let bytes):
                        let sizeText = legacyFormattedBytes(bytes.map(Int64.init))
                        self.executionMessage = sizeText == "—"
                            ? "Downloading \(name)…"
                            : "Downloading \(name) (\(sizeText))…"
                    case .willInstall(let name, let version):
                        self.executionMessage = "Installing \(name) \(version)…"
                    case .willRemove(let name):
                        self.executionMessage = "Removing \(name)…"
                    case .finished:
                        break
                    }
                    self.notify()
                }
            },
            completion: { [weak self] result in
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.isExecuting = false
                    switch result {
                    case .success(let updated):
                        self.installed = updated
                        self.queue.removeAll()
                        self.rebuildDerivedState()
                        self.executionError = nil
                        self.executionMessage = installer.isSimulated
                            ? "Recorded \(current.operations.count) operation(s) in Sydia's simulated registry. No system files were modified."
                            : "Finished \(current.operations.count) operation(s) using \(installer.displayName)."
                    case .failure(let error):
                        self.executionMessage = nil
                        self.executionError = Self.friendlyMessage(for: error)
                    }
                    self.persist()
                    self.notify()
                    completion?()
                }
            }
        )
    }

    /// Install a verified paid archive on behalf of `LegacyCommerce`.
    func installPaidArchive(
        record: PackageRecord,
        archiveData: Data,
        completion: @escaping (Result<Void, Error>) -> Void
    ) {
        if let expected = record.sha256, !expected.isEmpty {
            let actual = RepositoryClient.sha256Hex(archiveData)
            guard actual == expected.lowercased() else {
                completion(.failure(RepositoryError.checksumMismatch(path: record.name)))
                return
            }
        }
        let temp = FileManager.default.temporaryDirectory
            .appendingPathComponent("sydia-legacy-paid-\(UUID().uuidString)-\(record.name).deb")
        do {
            try archiveData.write(to: temp, options: .atomic)
        } catch {
            completion(.failure(error))
            return
        }
        let installer = self.installer
        installer.installLocalArchive(
            record,
            archiveURL: temp,
            installed: installed,
            progress: { _ in },
            completion: { [weak self] result in
                try? FileManager.default.removeItem(at: temp)
                DispatchQueue.main.async {
                    guard let self else { return }
                    switch result {
                    case .success(let updated):
                        self.installed = updated
                        self.rebuildDerivedState()
                        self.persist()
                        self.notify()
                        completion(.success(()))
                    case .failure(let error):
                        completion(.failure(error))
                    }
                }
            }
        )
    }
}
