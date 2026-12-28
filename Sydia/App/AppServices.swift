import Foundation
import SydiaCore

/// The persistent part of the app state, stored as JSON in Application Support.
struct PersistedState: Codable, Sendable {
    var sources: [RepositorySource]
    var installed: InstalledPackages
    var changeLog: [ChangeLogEntry]
    var refreshOnLaunch: Bool
    var lastRefresh: Date?
}

/// Loads and saves app state atomically. Index caches live next to it and are
/// managed by `RepositoryClient` / `SourceIndexCache`.
struct StatePersistence: Sendable {
    let stateURL: URL
    let cacheDirectory: URL

    static func live() -> StatePersistence {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Sydia", isDirectory: true)
        return StatePersistence(
            stateURL: base.appendingPathComponent("state.json"),
            cacheDirectory: base.appendingPathComponent("IndexCache", isDirectory: true)
        )
    }

    /// An isolated, temporary store for previews and UI tests.
    static func ephemeral() -> StatePersistence {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("Sydia-\(UUID().uuidString)", isDirectory: true)
        return StatePersistence(
            stateURL: base.appendingPathComponent("state.json"),
            cacheDirectory: base.appendingPathComponent("IndexCache", isDirectory: true)
        )
    }

    func load() -> PersistedState? {
        guard let data = try? Data(contentsOf: stateURL) else { return nil }
        return try? JSONDecoder().decode(PersistedState.self, from: data)
    }

    func save(_ state: PersistedState) {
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
            // Persistence failures must never crash the app; the next save retries.
            NSLog("Sydia: failed to persist state: \(error.localizedDescription)")
        }
    }
}

/// Everything the store needs from the outside world, injected for testability.
struct AppServices: Sendable {
    let repository: RepositoryClient
    let persistence: StatePersistence
    let installer: any PackageInstaller
    let profile: ClientProfile

    static func live() -> AppServices {
        let persistence = StatePersistence.live()
        let repository = RepositoryClient(cacheDirectory: persistence.cacheDirectory)
        #if targetEnvironment(simulator)
        let installer: any PackageInstaller = SimulatedInstaller()
        #else
        let detected: (any PackageInstaller)? = SystemInstaller.detect()
        let installer: any PackageInstaller = detected ?? SimulatedInstaller()
        #endif
        return AppServices(
            repository: repository,
            persistence: persistence,
            installer: installer,
            profile: .default
        )
    }
}
