import XCTest
@testable import SydiaCore

final class TransactionPlannerTests: XCTestCase {
    private var records: [PackageRecord] = []
    private var catalog: PackageCatalog!
    private var planner: TransactionPlanner!

    override func setUpWithError() throws {
        records = try Fixture.sampleRecords()
        catalog = PackageCatalog(records: records)
        planner = TransactionPlanner(catalog: catalog)
    }

    private func record(_ name: String) throws -> PackageRecord {
        try XCTUnwrap(records.first { $0.name == name })
    }

    private func installed(_ names: String..., at date: Date = Date(timeIntervalSince1970: 1_800_000_000)) throws -> InstalledPackages {
        var state = InstalledPackages()
        for name in names {
            state.install(try record(name), at: date)
        }
        return state
    }

    func testInstallResolvesDependenciesInOrder() throws {
        let plan = planner.plan(queue: [QueueItem(name: "com.example.alpha", action: .install)], installed: InstalledPackages())
        XCTAssertTrue(plan.issues.isEmpty, "Unexpected issues: \(plan.issues)")
        XCTAssertTrue(plan.isExecutable)
        XCTAssertEqual(plan.operations.map(\.package.name), [
            "com.example.core",  // Pre-Depends
            "com.example.gamma", // Depends of beta
            "com.example.beta",  // Depends of alpha
            "com.example.alpha",
        ])
        XCTAssertTrue(plan.operations.allSatisfy { $0.action == .install })
        XCTAssertEqual(plan.totalDownloadBytes, 1_024_000 + 128_000 + 256_000 + 512_000)
        XCTAssertNil(plan.operations.first?.installedVersion)
    }

    private func syntheticApp(dependingOn dependency: String) throws -> PackageRecord {
        var app = PackageRecord(name: "app", version: DebianVersion("1.0")!, architecture: "iphoneos-arm64", synopsis: "", section: "Tweaks")
        app.depends = [try XCTUnwrap(Dependency(dependency))]
        return app
    }

    func testInstallUsesAlternativeDependency() throws {
        // `app` depends on "firmware (>= 3.0) | legacy-firmware"; only the
        // first branch exists.
        var firmware = PackageRecord(name: "firmware", version: DebianVersion("3.2")!, architecture: "iphoneos-arm64", synopsis: "", section: "System")
        firmware.downloadSize = 100
        let app = try syntheticApp(dependingOn: "firmware (>= 3.0) | legacy-firmware")
        let localPlanner = TransactionPlanner(catalog: PackageCatalog(records: [app, firmware]))
        let plan = localPlanner.plan(queue: [QueueItem(name: "app", action: .install)], installed: InstalledPackages())
        XCTAssertTrue(plan.isExecutable, "\(plan.issues)")
        XCTAssertEqual(plan.operations.map(\.package.name), ["firmware", "app"])
        XCTAssertEqual(plan.operations.map(\.action), [.install, .install])
        XCTAssertEqual(plan.totalDownloadBytes, 100)
    }

    func testAlternativeFallsBackToSecondBranch() throws {
        var alternative = PackageRecord(name: "legacy-firmware", version: DebianVersion("1.0")!, architecture: "iphoneos-arm64", synopsis: "", section: "System")
        alternative.downloadSize = 50
        let app = try syntheticApp(dependingOn: "firmware (>= 3.0) | legacy-firmware")
        let localPlanner = TransactionPlanner(catalog: PackageCatalog(records: [app, alternative]))
        let plan = localPlanner.plan(queue: [QueueItem(name: "app", action: .install)], installed: InstalledPackages())
        XCTAssertTrue(plan.isExecutable, "\(plan.issues)")
        XCTAssertEqual(plan.operations.map(\.package.name), ["legacy-firmware", "app"])
    }

    func testVersionedAlternativeRequiresMatchingVersion() throws {
        var tooOld = PackageRecord(name: "firmware", version: DebianVersion("2.9")!, architecture: "iphoneos-arm64", synopsis: "", section: "System")
        tooOld.downloadSize = 100
        let app = try syntheticApp(dependingOn: "firmware (>= 3.0) | legacy-firmware")
        let localPlanner = TransactionPlanner(catalog: PackageCatalog(records: [app, tooOld]))
        let plan = localPlanner.plan(queue: [QueueItem(name: "app", action: .install)], installed: InstalledPackages())
        XCTAssertFalse(plan.isExecutable)
        XCTAssertTrue(plan.errors.contains { $0.message.contains("firmware (>= 3.0)") }, "\(plan.errors)")
        XCTAssertEqual(plan.errors.count, 1)
    }

    func testInstalledDependenciesAreReused() throws {
        let state = try installed("com.example.core", "com.example.gamma", "com.example.beta")
        let plan = planner.plan(queue: [QueueItem(name: "com.example.alpha", action: .install)], installed: state)
        XCTAssertTrue(plan.isExecutable)
        XCTAssertEqual(plan.operations.map(\.package.name), ["com.example.alpha"])
        XCTAssertEqual(plan.operations.first?.action, .install)
    }

    func testInstalledVirtualProviderSatisfiesDependency() throws {
        // Alpha conflicts with legacy, so use a dedicated provider for the
        // `firmware` alternative instead of the sample packages.
        var app = PackageRecord(name: "app", version: DebianVersion("1.0")!, architecture: "iphoneos-arm64", synopsis: "", section: "Tweaks")
        app.depends = [try XCTUnwrap(Dependency("firmware (>= 3.0)"))]
        var provider = PackageRecord(name: "fw-provider", version: DebianVersion("1.0")!, architecture: "iphoneos-arm64", synopsis: "", section: "System")
        provider.provides = [try XCTUnwrap(Dependency("firmware (= 3.5)"))]
        let localPlanner = TransactionPlanner(catalog: PackageCatalog(records: [app, provider]))
        var state = InstalledPackages()
        state.install(provider)
        let plan = localPlanner.plan(queue: [QueueItem(name: "app", action: .install)], installed: state)
        XCTAssertTrue(plan.isExecutable, "\(plan.issues)")
        XCTAssertEqual(plan.operations.map(\.package.name), ["app"])
    }

    func testUnversionedProviderDoesNotSatisfyVersionedDependency() throws {
        var app = PackageRecord(name: "app", version: DebianVersion("1.0")!, architecture: "iphoneos-arm64", synopsis: "", section: "Tweaks")
        app.depends = [try XCTUnwrap(Dependency("firmware (>= 3.0)"))]
        var provider = PackageRecord(name: "fw-provider", version: DebianVersion("1.0")!, architecture: "iphoneos-arm64", synopsis: "", section: "System")
        provider.provides = [try XCTUnwrap(Dependency("firmware"))]
        let localPlanner = TransactionPlanner(catalog: PackageCatalog(records: [app, provider]))
        let plan = localPlanner.plan(queue: [QueueItem(name: "app", action: .install)], installed: InstalledPackages())
        XCTAssertFalse(plan.isExecutable)
        XCTAssertFalse(plan.errors.isEmpty)
    }

    func testMissingDependencyIsAnError() throws {
        var orphan = PackageRecord(name: "orphan", version: DebianVersion("1.0")!, architecture: "iphoneos-arm64", synopsis: "", section: "Tweaks")
        orphan.depends = [try XCTUnwrap(Dependency("missing-lib (>= 1.0)"))]
        let localPlanner = TransactionPlanner(catalog: PackageCatalog(records: records + [orphan]))
        let plan = localPlanner.plan(queue: [QueueItem(name: "orphan", action: .install)], installed: InstalledPackages())
        XCTAssertFalse(plan.isExecutable)
        XCTAssertEqual(plan.errors.count, 1)
        XCTAssertTrue(plan.errors[0].message.contains("missing-lib"))
        XCTAssertTrue(plan.operations.map(\.package.name).contains("orphan"))
    }

    func testConflictingRequestedPackagesAreRejected() throws {
        let plan = planner.plan(
            queue: [
                QueueItem(name: "com.example.alpha", action: .install),
                QueueItem(name: "com.example.legacy", action: .install),
            ],
            installed: InstalledPackages()
        )
        XCTAssertFalse(plan.isExecutable)
        XCTAssertTrue(plan.errors.contains { $0.message.contains("Alpha conflicts with Legacy") }, "\(plan.errors)")
    }

    func testConflictWithInstalledPackageIsRejected() throws {
        let state = try installed("com.example.legacy")
        let plan = planner.plan(queue: [QueueItem(name: "com.example.alpha", action: .install)], installed: state)
        XCTAssertFalse(plan.isExecutable)
        XCTAssertTrue(plan.errors.contains { $0.message.contains("Alpha conflicts with Legacy") }, "\(plan.errors)")
    }

    func testRemovingConflictingPackageUnblocksInstall() throws {
        let state = try installed("com.example.legacy")
        let plan = planner.plan(
            queue: [
                QueueItem(name: "com.example.legacy", action: .remove),
                QueueItem(name: "com.example.alpha", action: .install),
            ],
            installed: state
        )
        XCTAssertTrue(plan.isExecutable, "\(plan.issues)")
        XCTAssertEqual(plan.operations.map(\.package.name), [
            "com.example.legacy", "com.example.core", "com.example.gamma", "com.example.beta", "com.example.alpha",
        ])
        XCTAssertEqual(plan.operations.first?.action, .remove)
        XCTAssertEqual(plan.operations.first?.installedVersion?.description, "1.0")
        XCTAssertEqual(plan.totalDownloadBytes, 1_024_000 + 128_000 + 256_000 + 512_000)
    }

    func testInstalledPackageConflictsWithNewArrival() throws {
        // Legacy does not declare the conflict; Alpha does. Add a custom
        // installed package that declares a conflict with Beta instead.
        var picky = PackageRecord(name: "picky", version: DebianVersion("1.0")!, architecture: "iphoneos-arm64", synopsis: "", section: "Tweaks")
        picky.conflicts = [try XCTUnwrap(Dependency("com.example.beta"))]
        let localPlanner = TransactionPlanner(catalog: PackageCatalog(records: records + [picky]))
        var state = InstalledPackages()
        state.install(picky)
        let plan = localPlanner.plan(queue: [QueueItem(name: "com.example.alpha", action: .install)], installed: state)
        XCTAssertFalse(plan.isExecutable)
        XCTAssertTrue(plan.errors.contains { $0.message.contains("Beta conflicts with installed package picky") }, "\(plan.errors)")
    }

    func testBreaksBehavesLikeConflicts() throws {
        var breaker = PackageRecord(name: "newcomer", version: DebianVersion("1.0")!, architecture: "iphoneos-arm64", synopsis: "", section: "Tweaks")
        breaker.breaks = [try XCTUnwrap(Dependency("com.example.gamma (<< 1.0)"))]
        let localPlanner = TransactionPlanner(catalog: PackageCatalog(records: records + [breaker]))
        let state = try installed("com.example.gamma")
        let plan = localPlanner.plan(queue: [QueueItem(name: "newcomer", action: .install)], installed: state)
        XCTAssertFalse(plan.isExecutable)
        XCTAssertTrue(plan.errors.contains { $0.message.contains("newcomer conflicts with Gamma") }, "\(plan.errors)")
    }

    func testRemovingEssentialPackageIsRejected() throws {
        let state = try installed("com.example.core")
        let plan = planner.plan(queue: [QueueItem(name: "com.example.core", action: .remove)], installed: state)
        XCTAssertFalse(plan.isExecutable)
        XCTAssertTrue(plan.operations.isEmpty)
        XCTAssertTrue(plan.errors.contains { $0.message.contains("essential") })
    }

    func testRemovingRequiredPackageIsRejected() throws {
        let state = try installed("com.example.core", "com.example.gamma", "com.example.beta")
        let plan = planner.plan(queue: [QueueItem(name: "com.example.gamma", action: .remove)], installed: state)
        XCTAssertFalse(plan.isExecutable)
        XCTAssertTrue(plan.errors.contains { $0.message.contains("Cannot remove Gamma: Beta depends on it") }, "\(plan.errors)")
    }

    func testRemovingDependentTogetherOrdersDependentFirst() throws {
        let state = try installed("com.example.core", "com.example.gamma", "com.example.beta")
        let plan = planner.plan(
            queue: [
                QueueItem(name: "com.example.gamma", action: .remove),
                QueueItem(name: "com.example.beta", action: .remove),
            ],
            installed: state
        )
        XCTAssertTrue(plan.isExecutable, "\(plan.issues)")
        XCTAssertEqual(plan.operations.map(\.package.name), ["com.example.beta", "com.example.gamma"])
        XCTAssertTrue(plan.operations.allSatisfy { $0.action == .remove })
        XCTAssertEqual(plan.totalDownloadBytes, 0)
    }

    func testUpgradeOnlyUpdatesOutdatedPackages() throws {
        // Simulate Beta 2.0 installed (the catalog has 2.1).
        let oldBeta = PackageRecord(name: "com.example.beta", version: DebianVersion("2.0")!, architecture: "iphoneos-arm64", synopsis: "", section: "Tweaks")
        var state = try installed("com.example.core", "com.example.gamma")
        state.install(oldBeta)

        let plan = planner.plan(queue: [QueueItem(name: "com.example.beta", action: .upgrade)], installed: state)
        XCTAssertTrue(plan.isExecutable, "\(plan.issues)")
        XCTAssertEqual(plan.operations.map(\.package.name), ["com.example.beta"])
        XCTAssertEqual(plan.operations.first?.action, .upgrade)
        XCTAssertEqual(plan.operations.first?.installedVersion?.description, "2.0")
        XCTAssertEqual(plan.operations.first?.package.versionString, "2.1")

        // Already up to date → nothing to do.
        let upToDate = planner.plan(queue: [QueueItem(name: "com.example.beta", action: .upgrade)], installed: try installed("com.example.beta", "com.example.gamma", "com.example.core"))
        XCTAssertTrue(upToDate.operations.isEmpty)
        XCTAssertTrue(upToDate.issues.isEmpty)
        XCTAssertFalse(upToDate.isExecutable)
    }

    func testUpgradeInstallsDependenciesThatAreMissing() throws {
        // Beta 2.0 installed without Gamma; upgrading must also install Gamma.
        let oldBeta = PackageRecord(name: "com.example.beta", version: DebianVersion("2.0")!, architecture: "iphoneos-arm64", synopsis: "", section: "Tweaks")
        var state = InstalledPackages()
        state.install(oldBeta)
        let plan = planner.plan(queue: [QueueItem(name: "com.example.beta", action: .upgrade)], installed: state)
        XCTAssertTrue(plan.isExecutable, "\(plan.issues)")
        XCTAssertEqual(plan.operations.map(\.package.name), ["com.example.gamma", "com.example.beta"])
        XCTAssertEqual(plan.operations.map(\.action), [.install, .upgrade])
    }

    func testUpgradeOfNotInstalledPackageInstallsIt() throws {
        let plan = planner.plan(queue: [QueueItem(name: "com.example.gamma", action: .upgrade)], installed: InstalledPackages())
        XCTAssertTrue(plan.isExecutable)
        XCTAssertEqual(plan.operations.map(\.action), [.install])
    }

    func testDowngradeWhenInstalledIsNewerThanCatalog() throws {
        let futureBeta = PackageRecord(name: "com.example.beta", version: DebianVersion("9.9")!, architecture: "iphoneos-arm64", synopsis: "", section: "Tweaks")
        var state = try installed("com.example.core", "com.example.gamma")
        state.install(futureBeta)

        // Upgrade is a no-op when the catalog has nothing newer.
        let upgrade = planner.plan(queue: [QueueItem(name: "com.example.beta", action: .upgrade)], installed: state)
        XCTAssertTrue(upgrade.operations.isEmpty)
        XCTAssertTrue(upgrade.issues.isEmpty)

        // Explicit install re-resolves to the catalog's best (older) version.
        let install = planner.plan(queue: [QueueItem(name: "com.example.beta", action: .install)], installed: state)
        XCTAssertTrue(install.isExecutable, "\(install.issues)")
        XCTAssertEqual(install.operations.map(\.action), [.downgrade])
        XCTAssertEqual(install.operations.first?.installedVersion?.description, "9.9")
        XCTAssertEqual(install.operations.first?.package.versionString, "2.1")
    }

    func testReinstallKeepsVersionAndOrdersDependenciesFirst() throws {
        let state = try installed("com.example.core", "com.example.gamma", "com.example.beta")
        let plan = planner.plan(queue: [QueueItem(name: "com.example.beta", action: .reinstall)], installed: state)
        XCTAssertTrue(plan.isExecutable, "\(plan.issues)")
        XCTAssertEqual(plan.operations.map(\.action), [.reinstall])
        XCTAssertEqual(plan.operations.first?.installedVersion?.description, "2.1")

        // Reinstalling something not installed performs a fresh install.
        let fresh = planner.plan(queue: [QueueItem(name: "com.example.gamma", action: .reinstall)], installed: InstalledPackages())
        XCTAssertEqual(fresh.operations.map(\.action), [.install])
    }

    func testInstallingAlreadyInstalledPackageIsNoOp() throws {
        let state = try installed("com.example.core", "com.example.gamma", "com.example.beta")
        let plan = planner.plan(queue: [QueueItem(name: "com.example.beta", action: .install)], installed: state)
        XCTAssertTrue(plan.operations.isEmpty)
        XCTAssertTrue(plan.issues.isEmpty)
        XCTAssertFalse(plan.isExecutable)
    }

    func testUnknownPackagesAndRemovingUninstalledPackages() throws {
        let state = try installed("com.example.gamma")
        let plan = planner.plan(
            queue: [
                QueueItem(name: "does.not.exist", action: .install),
                QueueItem(name: "also.not.installed", action: .remove),
            ],
            installed: state
        )
        XCTAssertFalse(plan.isExecutable)
        XCTAssertTrue(plan.operations.isEmpty)
        XCTAssertEqual(plan.errors.count, 1)
        XCTAssertTrue(plan.errors[0].message.contains("does.not.exist"))
        XCTAssertEqual(plan.warnings.count, 1)
        XCTAssertTrue(plan.warnings[0].message.contains("not installed"))
    }

    func testExplicitRemovalConflictsWithRequiredDependency() throws {
        let state = try installed("com.example.core", "com.example.gamma", "com.example.beta")
        // Removing Gamma fails because Beta needs it; such a plan is rejected.
        let plan = planner.plan(
            queue: [
                QueueItem(name: "com.example.gamma", action: .remove),
                QueueItem(name: "com.example.alpha", action: .install),
            ],
            installed: state
        )
        XCTAssertFalse(plan.isExecutable)
        XCTAssertTrue(plan.errors.contains { $0.message.contains("Cannot remove Gamma: Beta depends on it") }, "\(plan.errors)")
    }

    func testDuplicateQueueEntriesDoNotDuplicateOperations() throws {
        let plan = planner.plan(
            queue: [
                QueueItem(name: "com.example.gamma", action: .install),
                QueueItem(name: "com.example.gamma", action: .install),
            ],
            installed: InstalledPackages()
        )
        XCTAssertEqual(plan.operations.map(\.package.name), ["com.example.gamma"])
    }

    func testPlanCodableRoundTrip() throws {
        let plan = planner.plan(queue: [QueueItem(name: "com.example.beta", action: .install)], installed: InstalledPackages())
        let data = try JSONEncoder().encode(plan)
        let decoded = try JSONDecoder().decode(TransactionPlan.self, from: data)
        XCTAssertEqual(decoded.operations.map(\.package.name), ["com.example.gamma", "com.example.beta"])
        XCTAssertEqual(decoded.totalDownloadBytes, plan.totalDownloadBytes)
    }
}
