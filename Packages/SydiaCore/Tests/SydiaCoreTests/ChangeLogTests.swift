import XCTest
@testable import SydiaCore

final class ChangeLogTests: XCTestCase {
    func testSnapshotPicksBestVersionPerName() throws {
        let records = try Fixture.sampleRecords()
        let snapshot = ChangeLog.snapshot(of: records)
        XCTAssertEqual(snapshot["com.example.alpha"], "1.2.0-1")
        XCTAssertEqual(snapshot["com.example.gamma"], "0.5~beta1")
        XCTAssertEqual(snapshot.count, 6)
    }

    func testDiffAddedUpdatedRemoved() {
        let previous = ["alpha": "1.0", "beta": "2.0", "gone": "0.1"]
        let current = ["alpha": "1.0", "beta": "2.1", "new": "0.5"]
        let changes = ChangeLog.diff(previous: previous, current: current, sections: ["new": "Tweaks"])

        XCTAssertEqual(changes.added.map(\.name), ["new"])
        XCTAssertEqual(changes.added.first?.toVersion, "0.5")
        XCTAssertNil(changes.added.first?.fromVersion)
        XCTAssertEqual(changes.added.first?.section, "Tweaks")

        XCTAssertEqual(changes.updated.map(\.name), ["beta"])
        XCTAssertEqual(changes.updated.first?.fromVersion, "2.0")
        XCTAssertEqual(changes.updated.first?.toVersion, "2.1")

        XCTAssertEqual(changes.removed.map(\.name), ["gone"])
        XCTAssertEqual(changes.removed.first?.fromVersion, "0.1")
        XCTAssertNil(changes.removed.first?.toVersion)
        XCTAssertEqual(changes.count, 3)
        XCTAssertFalse(changes.isEmpty)
    }

    func testIdenticalSnapshotsProduceNoChanges() {
        let changes = ChangeLog.diff(previous: ["a": "1"], current: ["a": "1"])
        XCTAssertTrue(changes.isEmpty)
        XCTAssertEqual(changes, .empty)
    }

    func testEntriesForRefreshResult() {
        let sourceID = UUID()
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let result = SourceRefreshResult(
            sourceID: sourceID,
            sourceName: "Example",
            release: nil,
            records: [],
            changes: SourceChanges(
                added: [PackageChange(name: "new", section: "Tweaks", toVersion: "0.5")],
                updated: [PackageChange(name: "beta", fromVersion: "2.0", toVersion: "2.1")],
                removed: [PackageChange(name: "gone", fromVersion: "0.1")]
            ),
            refreshedAt: date,
            fromCache: false
        )
        let entries = ChangeLog.entries(for: result)
        XCTAssertEqual(entries.count, 3)
        XCTAssertEqual(entries.map(\.kind), [.added, .updated, .removed])
        XCTAssertTrue(entries.allSatisfy { $0.date == date && $0.sourceID == sourceID && $0.sourceName == "Example" })
        XCTAssertEqual(entries.map(\.packageName), ["new", "beta", "gone"])
        XCTAssertEqual(Set(entries.map(\.id)).count, 3)
    }
}
