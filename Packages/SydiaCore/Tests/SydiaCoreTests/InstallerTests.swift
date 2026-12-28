import XCTest
@testable import SydiaCore

private actor EventRecorder {
    private(set) var events: [InstallerEvent] = []

    func append(_ event: InstallerEvent) {
        events.append(event)
    }
}

final class InstallerTests: XCTestCase {
    private var records: [PackageRecord] = []
    private var planner: TransactionPlanner!

    override func setUpWithError() throws {
        records = try Fixture.sampleRecords()
        planner = TransactionPlanner(catalog: PackageCatalog(records: records))
    }

    private func record(_ name: String) throws -> PackageRecord {
        try XCTUnwrap(records.first { $0.name == name })
    }

    func testSimulatedInstallerAppliesPlanAndEmitsEvents() async throws {
        let plan = planner.plan(queue: [QueueItem(name: "com.example.beta", action: .install)], installed: InstalledPackages())
        let recorder = EventRecorder()
        let installer = SimulatedInstaller()
        XCTAssertTrue(installer.isSimulated)

        let result = try await installer.execute(plan, installed: InstalledPackages()) { event in
            await recorder.append(event)
        }

        XCTAssertEqual(result.count, 2)
        XCTAssertEqual(result["com.example.beta"]?.record.versionString, "2.1")
        XCTAssertEqual(result["com.example.gamma"]?.record.versionString, "0.5~beta1")
        XCTAssertNil(result["com.example.alpha"])

        let events = await recorder.events
        XCTAssertEqual(events, [
            .willDownload(name: "com.example.gamma", bytes: 128_000),
            .willInstall(name: "com.example.gamma", version: "0.5~beta1"),
            .finished(name: "com.example.gamma"),
            .willDownload(name: "com.example.beta", bytes: 256_000),
            .willInstall(name: "com.example.beta", version: "2.1"),
            .finished(name: "com.example.beta"),
        ])
    }

    func testSimulatedInstallerRemovesPackages() async throws {
        var initial = InstalledPackages()
        initial.install(try record("com.example.gamma"))
        initial.install(try record("com.example.beta"))
        let plan = planner.plan(queue: [QueueItem(name: "com.example.beta", action: .remove)], installed: initial)
        XCTAssertTrue(plan.isExecutable, "\(plan.issues)")

        let recorder = EventRecorder()
        let result = try await SimulatedInstaller().execute(plan, installed: initial) { event in
            await recorder.append(event)
        }
        XCTAssertEqual(result.count, 1)
        XCTAssertNotNil(result["com.example.gamma"])
        XCTAssertNil(result["com.example.beta"])
        let removalEvents = await recorder.events
        XCTAssertEqual(removalEvents, [
            .willRemove(name: "com.example.beta"),
            .finished(name: "com.example.beta"),
        ])
    }

    func testUpgradeReplacesInstalledVersion() async throws {
        var initial = InstalledPackages()
        initial.install(try record("com.example.gamma"))
        let oldBeta = PackageRecord(name: "com.example.beta", version: DebianVersion("2.0")!, architecture: "iphoneos-arm64", synopsis: "", section: "Tweaks")
        initial.install(oldBeta)

        let plan = planner.plan(queue: [QueueItem(name: "com.example.beta", action: .upgrade)], installed: initial)
        let result = try await SimulatedInstaller().execute(plan, installed: initial) { _ in }
        XCTAssertEqual(result["com.example.beta"]?.record.versionString, "2.1")
        XCTAssertEqual(result.count, 2)
    }

    func testSystemInstallerDetectionOnHost() {
        // On a stock Mac/iOS host no dpkg exists, so detection returns nil and
        // the app falls back to simulation. If dpkg happens to be installed,
        // the instance must report itself as a real backend.
        if let installer = SystemInstaller.detect() {
            XCTAssertFalse(installer.isSimulated)
            XCTAssertTrue(installer.dpkgPath.contains("dpkg"))
        } else {
            XCTAssertNil(SystemInstaller.detect())
        }
    }

    func testCommandRunnerCapturesOutputAndExitCode() throws {
        let output = try CommandRunner.run(executable: "/bin/echo", arguments: ["hello", "sydia"])
        XCTAssertTrue(output.succeeded)
        XCTAssertEqual(output.output.trimmingCharacters(in: .whitespacesAndNewlines), "hello sydia")

        let failing = try CommandRunner.run(executable: "/usr/bin/false", arguments: [])
        XCTAssertFalse(failing.succeeded)
        XCTAssertNotEqual(failing.exitCode, 0)
    }

    func testSimulatedInstallerInstallsLocalArchive() async throws {
        let record = try record("com.example.alpha")
        let recorder = EventRecorder()
        let result = try await SimulatedInstaller().installLocalArchive(
            record,
            archiveURL: URL(fileURLWithPath: "/tmp/does-not-need-to-exist.deb"),
            installed: InstalledPackages()
        ) { event in
            await recorder.append(event)
        }
        XCTAssertEqual(result["com.example.alpha"]?.record.name, "com.example.alpha")
        let events = await recorder.events
        XCTAssertEqual(events, [
            .willDownload(name: "com.example.alpha", bytes: record.downloadSize),
            .willInstall(name: "com.example.alpha", version: record.versionString),
            .finished(name: "com.example.alpha"),
        ])
    }
}
