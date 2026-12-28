import Foundation

/// A backend that applies a plan to Sydia's own installed-package registry
/// without touching the system. It is the default on stock iOS and in the
/// Simulator so the entire interface can be exercised safely.
public struct SimulatedInstaller: PackageInstaller {
    public let displayName = "Simulation"
    public let isSimulated = true

    public init() {}

    public func execute(
        _ plan: TransactionPlan,
        installed: InstalledPackages,
        progress: @escaping @Sendable (InstallerEvent) async -> Void
    ) async throws -> InstalledPackages {
        var state = installed
        let now = Date()
        for operation in plan.operations {
            switch operation.action {
            case .remove:
                await progress(.willRemove(name: operation.package.name))
                state.remove(name: operation.package.name)
                await progress(.finished(name: operation.package.name))
            case .install, .upgrade, .downgrade, .reinstall:
                await progress(.willDownload(name: operation.package.name, bytes: operation.package.downloadSize))
                await progress(.willInstall(name: operation.package.name, version: operation.package.versionString))
                state.install(operation.package, at: now)
                await progress(.finished(name: operation.package.name))
            }
        }
        return state
    }

    public func installLocalArchive(
        _ record: PackageRecord,
        archiveURL: URL,
        installed: InstalledPackages,
        progress: @escaping @Sendable (InstallerEvent) async -> Void
    ) async throws -> InstalledPackages {
        var state = installed
        await progress(.willDownload(name: record.name, bytes: record.downloadSize))
        await progress(.willInstall(name: record.name, version: record.versionString))
        state.install(record, at: Date())
        await progress(.finished(name: record.name))
        return state
    }
}
