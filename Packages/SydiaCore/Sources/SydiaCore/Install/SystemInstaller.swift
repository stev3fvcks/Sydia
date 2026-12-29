import Darwin
import Foundation

/// Runs an executable and captures its combined stdout/stderr.
public enum CommandRunner {
    public struct Output: Sendable, Equatable {
        public let exitCode: Int32
        public let output: String

        public var succeeded: Bool { exitCode == 0 }
    }

    /// Runs `executable` with `arguments` via `posix_spawn` (available on iOS,
    /// unlike `Process`) and waits for it to exit. Blocking: call off the main
    /// thread.
    public static func run(executable: String, arguments: [String]) throws -> Output {
        let logURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("sydia-command-\(UUID().uuidString).log")
        FileManager.default.createFile(atPath: logURL.path, contents: nil)
        defer { try? FileManager.default.removeItem(at: logURL) }

        var actions: posix_spawn_file_actions_t?
        posix_spawn_file_actions_init(&actions)
        defer { posix_spawn_file_actions_destroy(&actions) }
        posix_spawn_file_actions_addopen(&actions, STDOUT_FILENO, logURL.path, O_WRONLY | O_CREAT | O_TRUNC, 0o600)
        posix_spawn_file_actions_adddup2(&actions, STDOUT_FILENO, STDERR_FILENO)

        let argv: [UnsafeMutablePointer<CChar>?] = ([executable] + arguments).map { strdup($0) } + [nil]
        defer { for argument in argv { free(argument) } }

        var pid: pid_t = 0
        let spawnStatus = posix_spawn(&pid, executable, &actions, nil, argv, nil)
        guard spawnStatus == 0 else {
            throw RepositoryError.commandFailed("Could not start \(executable) (error \(spawnStatus))")
        }

        var waitStatus: Int32 = 0
        while waitpid(pid, &waitStatus, 0) == -1 && errno == EINTR {}

        let exitCode: Int32
        if (waitStatus & 0x7F) == 0 {
            exitCode = (waitStatus >> 8) & 0xFF
        } else {
            exitCode = -(waitStatus & 0x7F)
        }
        let output = (try? String(contentsOf: logURL, encoding: .utf8)) ?? ""
        return Output(exitCode: exitCode, output: output)
    }
}

/// A real installation backend that downloads `.deb` archives, verifies their
/// checksums and drives a `dpkg` executable found on the device.
///
/// This backend is experimental: on stock iOS no `dpkg` exists, so
/// ``detect(dpkgPath:)`` returns `nil` and Sydia falls back to
/// ``SimulatedInstaller``. On jailbroken/rootless devices `dpkg` must be
/// reachable by the app process (real package managers delegate to a
/// privileged helper, which Sydia does not ship yet).
public struct SystemInstaller: PackageInstaller {
    public let http: any HTTPClient
    public let dpkgPath: String
    public let queryPath: String?

    public var displayName: String { "dpkg (\(dpkgPath))" }
    public let isSimulated = false

    public init(http: any HTTPClient = URLSessionHTTPClient(), dpkgPath: String) {
        self.http = http
        self.dpkgPath = dpkgPath
        let directory = (dpkgPath as NSString).deletingLastPathComponent
        let query = (directory as NSString).appendingPathComponent("dpkg-query")
        self.queryPath = FileManager.default.isExecutableFile(atPath: query) ? query : nil
    }

    /// Returns an installer when a usable `dpkg` binary exists on this device.
    public static func detect(http: any HTTPClient = URLSessionHTTPClient()) -> SystemInstaller? {
        for path in ["/var/jb/usr/bin/dpkg", "/usr/bin/dpkg", "/opt/procursus/bin/dpkg"]
        where FileManager.default.isExecutableFile(atPath: path) {
            return SystemInstaller(http: http, dpkgPath: path)
        }
        return nil
    }

    // MARK: - Callback API (iOS 12+)

    public func execute(
        _ plan: TransactionPlan,
        installed: InstalledPackages,
        progress: @escaping @Sendable (InstallerEvent) -> Void,
        completion: @escaping @Sendable (Result<InstalledPackages, Error>) -> Void
    ) {
        DispatchQueue.global(qos: .userInitiated).async {
            completion(Result {
                try executeSync(plan, installed: installed, progress: progress)
            })
        }
    }

    public func installLocalArchive(
        _ record: PackageRecord,
        archiveURL: URL,
        installed: InstalledPackages,
        progress: @escaping @Sendable (InstallerEvent) -> Void,
        completion: @escaping @Sendable (Result<InstalledPackages, Error>) -> Void
    ) {
        DispatchQueue.global(qos: .userInitiated).async {
            completion(Result {
                try installLocalArchiveSync(
                    record,
                    archiveURL: archiveURL,
                    installed: installed,
                    progress: progress
                )
            })
        }
    }

    // MARK: - Synchronous API (legacy callers; run off the main thread)

    public func executeSync(
        _ plan: TransactionPlan,
        installed: InstalledPackages,
        progress: @Sendable (InstallerEvent) -> Void = { _ in }
    ) throws -> InstalledPackages {
        var state = installed
        let now = Date()

        for operation in plan.operations {
            switch operation.action {
            case .remove:
                progress(.willRemove(name: operation.package.name))
                let output = try CommandRunner.run(executable: dpkgPath, arguments: ["--remove", operation.package.name])
                guard output.succeeded else {
                    throw RepositoryError.commandFailed(output.output.isEmpty ? "dpkg --remove failed" : output.output)
                }
                state.remove(name: operation.package.name)
                progress(.finished(name: operation.package.name))
            case .install, .upgrade, .downgrade, .reinstall:
                let record = operation.package
                progress(.willDownload(name: record.name, bytes: record.downloadSize))
                let archiveURL = try download(record)
                defer { try? FileManager.default.removeItem(at: archiveURL) }

                progress(.willInstall(name: record.name, version: record.versionString))
                let output = try CommandRunner.run(executable: dpkgPath, arguments: ["--install", archiveURL.path])
                guard output.succeeded else {
                    throw RepositoryError.commandFailed(output.output.isEmpty ? "dpkg --install failed" : output.output)
                }
                state.install(record, at: now)
                progress(.finished(name: record.name))
            }
        }
        return state
    }

    /// Install a caller-provided `.deb` archive with `dpkg` (paid packages are
    /// downloaded with the store's licensed endpoint and verified by the caller
    /// before reaching this method).
    public func installLocalArchiveSync(
        _ record: PackageRecord,
        archiveURL: URL,
        installed: InstalledPackages,
        progress: @Sendable (InstallerEvent) -> Void = { _ in }
    ) throws -> InstalledPackages {
        var state = installed
        progress(.willInstall(name: record.name, version: record.versionString))
        let output = try CommandRunner.run(executable: dpkgPath, arguments: ["--install", archiveURL.path])
        guard output.succeeded else {
            throw RepositoryError.commandFailed(output.output.isEmpty ? "dpkg --install failed" : output.output)
        }
        state.install(record, at: Date())
        progress(.finished(name: record.name))
        return state
    }

    private func download(_ record: PackageRecord) throws -> URL {
        guard let url = record.downloadURL else {
            throw RepositoryError.invalidURL(record.filename ?? record.name)
        }
        let response = try http.getSync(url, headers: [:])
        guard response.statusCode == 200 else {
            throw RepositoryError.httpStatus(response.statusCode, url: url.absoluteString)
        }
        let entry = ReleaseFile.Entry(
            path: url.lastPathComponent,
            size: record.downloadSize,
            sha256: record.sha256,
            sha1: record.sha1,
            md5: record.md5
        )
        try RepositoryClient.verify(response.body, against: entry, path: url.lastPathComponent)

        let destination = FileManager.default.temporaryDirectory
            .appendingPathComponent("sydia-\(UUID().uuidString)-\(url.lastPathComponent)")
        try response.body.write(to: destination, options: .atomic)
        return destination
    }
}
