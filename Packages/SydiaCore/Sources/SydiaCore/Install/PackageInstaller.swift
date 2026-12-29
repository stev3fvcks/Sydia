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
///
/// The protocol requirements are callback based so the module compiles for
/// iOS 12. Modern callers get `async` convenience overloads from the extension
/// below; legacy callers (iOS 12) use the callbacks directly or the synchronous
/// `SystemInstaller` helpers.
public protocol PackageInstaller: Sendable {
    var displayName: String { get }
    /// `true` for backends that only update Sydia's own installed registry.
    var isSimulated: Bool { get }

    func execute(
        _ plan: TransactionPlan,
        installed: InstalledPackages,
        progress: @escaping @Sendable (InstallerEvent) -> Void,
        completion: @escaping @Sendable (Result<InstalledPackages, Error>) -> Void
    )

    /// Install a single archive supplied by the caller (used for licensed
    /// downloads of paid packages, which are not listed in the public APT
    /// index). Implementations must verify/install `archiveURL` and return the
    /// updated registry.
    func installLocalArchive(
        _ record: PackageRecord,
        archiveURL: URL,
        installed: InstalledPackages,
        progress: @escaping @Sendable (InstallerEvent) -> Void,
        completion: @escaping @Sendable (Result<InstalledPackages, Error>) -> Void
    )
}

@available(iOS 13.0, macOS 10.15, *)
public extension PackageInstaller {
    /// Async wrapper over the callback requirement, preserving event order.
    func execute(
        _ plan: TransactionPlan,
        installed: InstalledPackages,
        progress: @escaping @Sendable (InstallerEvent) async -> Void
    ) async throws -> InstalledPackages {
        let (stream, streamContinuation) = AsyncStream<InstallerEvent>.makeStream()
        let consumer = Task {
            for await event in stream {
                await progress(event)
            }
        }
        do {
            let result: InstalledPackages = try await withCheckedThrowingContinuation { continuation in
                execute(
                    plan,
                    installed: installed,
                    progress: { event in streamContinuation.yield(event) },
                    completion: { outcome in
                        streamContinuation.finish()
                        continuation.resume(with: outcome)
                    }
                )
            }
            await consumer.value
            return result
        } catch {
            await consumer.value
            throw error
        }
    }

    func installLocalArchive(
        _ record: PackageRecord,
        archiveURL: URL,
        installed: InstalledPackages,
        progress: @escaping @Sendable (InstallerEvent) async -> Void
    ) async throws -> InstalledPackages {
        let (stream, streamContinuation) = AsyncStream<InstallerEvent>.makeStream()
        let consumer = Task {
            for await event in stream {
                await progress(event)
            }
        }
        do {
            let result: InstalledPackages = try await withCheckedThrowingContinuation { continuation in
                installLocalArchive(
                    record,
                    archiveURL: archiveURL,
                    installed: installed,
                    progress: { event in streamContinuation.yield(event) },
                    completion: { outcome in
                        streamContinuation.finish()
                        continuation.resume(with: outcome)
                    }
                )
            }
            await consumer.value
            return result
        } catch {
            await consumer.value
            throw error
        }
    }
}
