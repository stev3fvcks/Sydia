import Foundation

/// Progress events emitted while executing a transaction plan.
public enum InstallerEvent: Sendable, Hashable {
    case willDownload(name: String, bytes: Int?)
    case willInstall(name: String, version: String)
    case willRemove(name: String)
    case finished(name: String)
}

/// The boundary between planning (pure) and applying a plan to the device.
///
/// Sydia ships two backends:
/// - ``SimulatedInstaller`` keeps a virtual installed set and works anywhere,
///   including stock iOS and the Simulator.
/// - ``SystemInstaller`` downloads `.deb` archives and drives a real `dpkg`
///   binary when one is present (jailbroken/rootless devices).
public protocol PackageInstaller: Sendable {
    var displayName: String { get }
    /// `true` for backends that only update Sydia's own installed registry.
    var isSimulated: Bool { get }
    func execute(
        _ plan: TransactionPlan,
        installed: InstalledPackages,
        progress: @escaping @Sendable (InstallerEvent) async -> Void
    ) async throws -> InstalledPackages

    /// Install a single archive supplied by the caller (used for licensed
    /// downloads of paid packages, which are not listed in the public APT
    /// index). Implementations must verify/install `archiveURL` and return the
    /// updated registry.
    func installLocalArchive(
        _ record: PackageRecord,
        archiveURL: URL,
        installed: InstalledPackages,
        progress: @escaping @Sendable (InstallerEvent) async -> Void
    ) async throws -> InstalledPackages
}
