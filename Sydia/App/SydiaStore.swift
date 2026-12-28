import CryptoKit
import Foundation
import Observation
import SydiaCore

/// Progress and outcome of the currently executing transaction.
struct ExecutionState: Equatable, Sendable {
    var isRunning = false
    var message = ""
    var completedCount = 0
    var totalCount = 0
    var errorMessage: String?
    var completionMessage: String?
}

/// The single source of truth for the app.
///
/// Owns repositories, the merged catalog, the installed registry, the Changes
/// feed, the install queue and its resolved transaction plan. All mutations
/// happen on the main actor; network and parsing work runs off-main inside
/// `SydiaCore`.
@MainActor
@Observable
final class SydiaStore {
    // MARK: Persistent state

    private(set) var sources: [RepositorySource]
    private(set) var installed: InstalledPackages
    private(set) var changeLog: [ChangeLogEntry]
    private(set) var refreshOnLaunch: Bool
    private(set) var lastRefresh: Date?

    // MARK: Repository / catalog state

    private(set) var catalog = PackageCatalog()
    private(set) var releases: [UUID: ReleaseFile] = [:]
    private(set) var recordCounts: [UUID: Int] = [:]
    private(set) var refreshErrors: [UUID: String] = [:]
    private(set) var refreshingSourceIDs: Set<UUID> = []
    private(set) var isRefreshingAll = false
    private(set) var cacheBytes = 0

    // MARK: Queue state

    private(set) var queue: [QueueItem] = []
    private(set) var plan: TransactionPlan = .empty
    private(set) var execution = ExecutionState()
    /// Search field contents; kept on the store so deep links can fill it in.
    var searchQuery = ""
    /// Repository requested through a `sydia://source?...` deep link. The
    /// Sources tab presents an explicit confirmation sheet while this is set;
    /// nothing is added or refreshed until the user accepts.
    var pendingSourceAddition: RepositorySource?

    // MARK: Lifecycle

    private(set) var hasBootstrapped = false

    let installerName: String
    let installerIsSimulated: Bool

    private let services: AppServices
    private var recordsBySource: [UUID: [PackageRecord]] = [:]

    init(services: AppServices = .live()) {
        self.services = services
        self.sources = DefaultSources.make()
        self.installed = InstalledPackages()
        self.changeLog = []
        self.refreshOnLaunch = true
        self.installerName = services.installer.displayName
        self.installerIsSimulated = services.installer.isSimulated
    }

    /// Loads persisted state and cached indexes, then refreshes on launch.
    func bootstrap() async {
        guard !hasBootstrapped else { return }
        hasBootstrapped = true

        if let saved = services.persistence.load() {
            sources = saved.sources
            installed = saved.installed
            changeLog = saved.changeLog
            refreshOnLaunch = saved.refreshOnLaunch
            lastRefresh = saved.lastRefresh
        }

        let cached = await services.repository.loadCached()
        let knownIDs = Set(sources.map(\.id))
        for result in cached where knownIDs.contains(result.sourceID) {
            recordsBySource[result.sourceID] = result.records
            if let release = result.release {
                releases[result.sourceID] = release
            }
        }
        rebuildDerivedState()
        cacheBytes = await services.repository.cacheSize()

        if refreshOnLaunch {
            await refreshAll()
        }
    }

    // MARK: Formatting helpers

    func displayName(for source: RepositorySource) -> String {
        releases[source.id]?.displayName ?? source.label ?? source.host
    }

    /// Storefront origins (scheme://host[:port]) for enabled repository
    /// sources, in source order. Multiple sources on the same host share one
    /// store account.
    var storefrontSources: [StorefrontSource] {
        var seen = Set<String>()
        var result: [StorefrontSource] = []
        for source in sources where source.isEnabled {
            guard let base = source.baseURL, let origin = StoreKeys.originURL(from: base) else { continue }
            let key = StoreKeys.key(for: origin)
            if seen.insert(key).inserted {
                result.append(StorefrontSource(baseURL: origin, name: displayName(for: source)))
            }
        }
        return result
    }

    func sourceName(for record: PackageRecord) -> String? {
        guard let id = record.sourceID, let source = sources.first(where: { $0.id == id }) else { return nil }
        return displayName(for: source)
    }

    /// Best record for a package, falling back to the installed copy when the
    /// source no longer publishes it.
    func record(named name: String) -> PackageRecord? {
        catalog.best(named: name) ?? installed[name]?.record
    }

    func installedRecord(named name: String) -> InstalledPackage? {
        installed[name]
    }

    /// Every package published by one repository (best record per name).
    func packages(in sourceID: UUID) -> [PackageRecord] {
        PackageCatalog(records: recordsBySource[sourceID] ?? []).allPackages
    }

    // MARK: Derived state

    private func rebuildDerivedState() {
        var records: [PackageRecord] = []
        var counts: [UUID: Int] = [:]
        for source in sources where source.isEnabled {
            guard let list = recordsBySource[source.id] else { continue }
            records.append(contentsOf: list)
            counts[source.id] = list.count
        }
        let architectures = services.profile.architectures
        catalog = PackageCatalog(
            records: records,
            preferredArchitecture: architectures.first ?? Platform.preferredArchitecture,
            legacyArchitectures: Array(architectures.dropFirst())
        )
        recordCounts = counts
        recomputePlan()
    }

    // MARK: Refreshing

    func refreshAll() async {
        let targets = sources.filter(\.isEnabled)
        guard !targets.isEmpty else { return }
        isRefreshingAll = true
        await withTaskGroup(of: Void.self) { group in
            for source in targets {
                group.addTask { [weak self] in
                    await self?.refresh(source)
                }
            }
        }
        isRefreshingAll = false
        cacheBytes = await services.repository.cacheSize()
    }

    func refresh(_ source: RepositorySource) async {
        guard source.baseURL != nil else {
            refreshErrors[source.id] = "Invalid repository URL"
            return
        }
        guard !refreshingSourceIDs.contains(source.id) else { return }
        refreshingSourceIDs.insert(source.id)
        refreshErrors[source.id] = nil
        defer { refreshingSourceIDs.remove(source.id) }

        do {
            let result = try await services.repository.refresh(
                source,
                architectures: services.profile.architectures
            )
            apply(result, for: source)
        } catch {
            refreshErrors[source.id] = Self.friendlyMessage(for: error)
        }
    }

    private func apply(_ result: SourceRefreshResult, for source: RepositorySource) {
        recordsBySource[source.id] = result.records
        if let release = result.release {
            releases[source.id] = release
        }
        rebuildDerivedState()

        if !result.changes.isEmpty {
            let entries = ChangeLog.entries(for: result, date: result.refreshedAt)
            changeLog.insert(contentsOf: entries, at: 0)
            if changeLog.count > 2000 {
                changeLog.removeLast(changeLog.count - 2000)
            }
        }
        lastRefresh = Date()
        persist()
    }

    static func friendlyMessage(for error: Error) -> String {
        if let repositoryError = error as? RepositoryError {
            return repositoryError.errorDescription ?? "Repository error"
        }
        if let urlError = error as? URLError {
            switch urlError.code {
            case .notConnectedToInternet:
                return "No internet connection"
            case .timedOut:
                return "The request timed out"
            case .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed:
                return "Could not reach the server"
            case .serverCertificateUntrusted, .serverCertificateHasBadDate,
                 .serverCertificateHasUnknownRoot, .secureConnectionFailed:
                return "The server's TLS certificate could not be verified"
            default:
                return urlError.localizedDescription
            }
        }
        return error.localizedDescription
    }

    // MARK: Source management

    /// Adds repositories from a URL, an APT one-line entry or a deb822 stanza
    /// and refreshes everything that was added. Returns the newly added sources.
    @discardableResult
    func addSources(from text: String) async -> [RepositorySource] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        var candidates = RepositorySource.parse(trimmed)
        if candidates.isEmpty, let normalized = RepositorySource.normalizeURI(trimmed) {
            candidates = [RepositorySource(uri: normalized, suite: "./", label: URL(string: normalized)?.host)]
        }

        return await addRepositories(candidates)
    }

    /// Adds repositories that are not already present, refreshes each one and
    /// returns the ones that were newly added.
    @discardableResult
    private func addRepositories(_ candidates: [RepositorySource]) async -> [RepositorySource] {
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

        for source in added {
            await refresh(source)
        }
        cacheBytes = await services.repository.cacheSize()
        return added
    }

    /// Confirms a repository requested through a `sydia://source?...` link.
    /// Returns `true` when the repository was newly added and refreshed.
    @discardableResult
    func confirmPendingSourceAddition() async -> Bool {
        guard let source = pendingSourceAddition else { return false }
        pendingSourceAddition = nil
        let added = await addRepositories([source])
        return !added.isEmpty
    }

    func cancelPendingSourceAddition() {
        pendingSourceAddition = nil
    }

    func removeSource(id: UUID) async {
        guard let index = sources.firstIndex(where: { $0.id == id }) else { return }
        sources.remove(at: index)
        recordsBySource[id] = nil
        releases[id] = nil
        refreshErrors[id] = nil
        rebuildDerivedState()
        // Drop queued entries that are neither published nor installed anymore.
        queue.removeAll { item in
            catalog.best(named: item.name) == nil && installed[item.name] == nil
        }
        recomputePlan()
        persist()
        await services.repository.removeCached(sourceID: id)
        cacheBytes = await services.repository.cacheSize()
    }

    func setSourceEnabled(id: UUID, enabled: Bool) async {
        guard let index = sources.firstIndex(where: { $0.id == id }) else { return }
        guard sources[index].isEnabled != enabled else { return }
        sources[index].isEnabled = enabled
        rebuildDerivedState()
        persist()
        if enabled, recordsBySource[id] == nil {
            await refresh(sources[index])
        }
    }

    /// Restores the built-in repository list, keeping installed packages and
    /// the Changes history. Non-built-in sources and their caches are dropped.
    func resetDefaultSources() async {
        let defaults = DefaultSources.make()
        let removed = sources.filter { source in !defaults.contains(where: { $0.id == source.id && $0.isSameRepository(as: source) }) }
        sources = defaults
        for source in removed {
            recordsBySource[source.id] = nil
            releases[source.id] = nil
            refreshErrors[source.id] = nil
            await services.repository.removeCached(sourceID: source.id)
        }
        rebuildDerivedState()
        persist()
        await refreshAll()
    }

    func clearChangeLog() {
        changeLog.removeAll()
        persist()
    }

    func setRefreshOnLaunch(_ value: Bool) {
        refreshOnLaunch = value
        persist()
    }

    // MARK: Queue

    func queuedAction(for name: String) -> QueueAction? {
        queue.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }?.action
    }

    /// Adds an action for a package, or removes it when the same action is
    /// already queued. Queue entries are unique per package name.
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
        recomputePlan()
    }

    /// Idempotently queues an action (used by deep links; unlike
    /// `toggleQueue`, calling it twice does not remove the entry).
    func enqueue(name: String, action: QueueAction) {
        if let index = queue.firstIndex(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
            if queue[index].action != action {
                queue[index].action = action
            }
        } else {
            queue.append(QueueItem(name: name, action: action))
        }
        recomputePlan()
    }

    func removeQueueItem(id: String) {
        queue.removeAll { $0.id == id }
        recomputePlan()
    }

    func clearQueue() {
        queue.removeAll()
        recomputePlan()
    }

    private func recomputePlan() {
        plan = TransactionPlanner(catalog: catalog).plan(queue: queue, installed: installed)
    }

    // MARK: Transaction execution

    func confirmQueue() async {
        let currentPlan = plan
        guard currentPlan.isExecutable, !execution.isRunning else { return }

        execution = ExecutionState(
            isRunning: true,
            message: "Preparing…",
            completedCount: 0,
            totalCount: currentPlan.operations.count
        )

        let installer = services.installer
        do {
            let updated = try await installer.execute(currentPlan, installed: installed) { [weak self] event in
                await self?.handle(event)
            }
            installed = updated
            queue.removeAll()
            rebuildDerivedState()
            persist()
            execution.isRunning = false
            execution.message = "Done"
            execution.completionMessage = installer.isSimulated
                ? "Recorded \(currentPlan.operations.count) operation(s) in Sydia's simulated package registry. No system files were modified."
                : "Finished \(currentPlan.operations.count) operation(s) using \(installer.displayName)."
        } catch {
            execution.isRunning = false
            execution.errorMessage = Self.friendlyMessage(for: error)
        }
    }

    private func handle(_ event: InstallerEvent) {
        switch event {
        case .willDownload(let name, let bytes):
            if let bytes, bytes > 0 {
                execution.message = "Downloading \(name) (\(Self.byteString(bytes)))…"
            } else {
                execution.message = "Downloading \(name)…"
            }
        case .willInstall(let name, let version):
            execution.message = "Installing \(name) \(version)…"
        case .willRemove(let name):
            execution.message = "Removing \(name)…"
        case .finished:
            execution.completedCount += 1
        }
    }

    func dismissExecutionMessage() {
        execution.errorMessage = nil
        execution.completionMessage = nil
    }

    static func byteString(_ bytes: Int) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }

    // MARK: Paid packages

    /// Install a paid package after `CommerceModel` downloaded and verified the
    /// licensed archive. The archive checksum is re-checked here, a synthetic
    /// `PackageRecord` is built from the store catalog metadata and the active
    /// installer applies it (`dpkg --install` on jailbroken devices, or the
    /// simulated registry on stock iOS / the Simulator).
    func installPaidPackage(product: ProductInfo, archiveData: Data) async throws {
        let digest = SHA256.hash(data: archiveData).map { String(format: "%02x", $0) }.joined()
        if let expected = product.sha256?.lowercased(), !expected.isEmpty, digest != expected {
            throw PaidInstallError.checksumMismatch
        }
        let source = sources.first { source in
            source.baseURL
                .flatMap { StoreKeys.originURL(from: $0) }
                .map { StoreKeys.key(for: $0) } == product.storeKey
        }
        var fields: [ControlStanza.Field] = [
            .init(name: "Package", value: product.name),
            .init(name: "Version", value: product.version),
            .init(name: "Architecture", value: product.architecture),
            .init(name: "Name", value: product.title),
            .init(name: "Section", value: product.section.isEmpty ? "Uncategorized" : product.section),
            .init(name: "Description", value: product.synopsis),
            .init(name: "SHA256", value: product.sha256 ?? digest),
        ]
        if product.sizeBytes > 0 {
            fields.append(.init(name: "Size", value: String(product.sizeBytes)))
        }
        if let installed = product.installedSizeKiB {
            fields.append(.init(name: "Installed-Size", value: String(installed)))
        }
        if let depends = product.depends, !depends.isEmpty {
            fields.append(.init(name: "Depends", value: depends))
        }
        guard let record = PackageRecord(
            stanza: ControlStanza(fields: fields),
            sourceID: source?.id,
            baseURL: source?.baseURL
        ) else {
            throw PaidInstallError.invalidMetadata
        }

        let temp = FileManager.default.temporaryDirectory
            .appendingPathComponent("sydia-paid-\(UUID().uuidString)-\(product.name).deb")
        try archiveData.write(to: temp, options: .atomic)
        defer { try? FileManager.default.removeItem(at: temp) }

        let updated = try await services.installer.installLocalArchive(
            record,
            archiveURL: temp,
            installed: installed
        ) { [weak self] event in
            await self?.handle(event)
        }
        installed = updated
        rebuildDerivedState()
        persist()
    }

    // MARK: Persistence

    private func persist() {
        services.persistence.save(PersistedState(
            sources: sources,
            installed: installed,
            changeLog: changeLog,
            refreshOnLaunch: refreshOnLaunch,
            lastRefresh: lastRefresh
        ))
    }
}

/// Errors raised while installing a paid package from a licensed download.
enum PaidInstallError: LocalizedError, Sendable {
    case checksumMismatch
    case invalidMetadata

    var errorDescription: String? {
        switch self {
        case .checksumMismatch:
            return "The downloaded package failed its SHA-256 checksum verification."
        case .invalidMetadata:
            return "The store catalog did not contain valid package metadata."
        }
    }
}
