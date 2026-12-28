import XCTest
@testable import SydiaCore

final class DebianVersionTests: XCTestCase {
    func testParsesEpochUpstreamRevision() throws {
        let version = try XCTUnwrap(DebianVersion("2:1.2.3~beta1-4ubuntu2"))
        XCTAssertEqual(version.epoch, 2)
        XCTAssertEqual(version.upstream, "1.2.3~beta1")
        XCTAssertEqual(version.revision, "4ubuntu2")
        XCTAssertEqual(version.description, "2:1.2.3~beta1-4ubuntu2")
        XCTAssertTrue(version.isPrerelease)
    }

    func testRevisionSplitsAtLastHyphen() throws {
        let version = try XCTUnwrap(DebianVersion("1.0-2-3"))
        XCTAssertEqual(version.upstream, "1.0-2")
        XCTAssertEqual(version.revision, "3")
    }

    func testDefaultEpochAndMissingRevision() throws {
        let version = try XCTUnwrap(DebianVersion("1.0"))
        XCTAssertEqual(version.epoch, 0)
        XCTAssertEqual(version.upstream, "1.0")
        XCTAssertNil(version.revision)
    }

    func testRejectsMalformedVersions() {
        XCTAssertNil(DebianVersion(""))
        XCTAssertNil(DebianVersion("   "))
        XCTAssertNil(DebianVersion("abc:1.0"))
        XCTAssertNil(DebianVersion("1.0-"))
        XCTAssertNil(DebianVersion("-1.0"))
        XCTAssertNil(DebianVersion("1.0 beta"))
    }

    func testNumericComparison() {
        XCTAssertLessThan(DebianVersion("1.9")!, DebianVersion("1.10")!)
        XCTAssertLessThan(DebianVersion("1.0-2")!, DebianVersion("1.0-10")!)
        XCTAssertLessThan(DebianVersion("0.0.1")!, DebianVersion("0.1")!)
    }

    func testTildeSortsBeforeEverything() {
        XCTAssertLessThan(DebianVersion("1.0~beta1")!, DebianVersion("1.0")!)
        XCTAssertLessThan(DebianVersion("1.0~~")!, DebianVersion("1.0~")!)
        XCTAssertLessThan(DebianVersion("1.0~")!, DebianVersion("1.0")!)
        XCTAssertLessThan(DebianVersion("1.0-1~bpo1")!, DebianVersion("1.0-1")!)
    }

    func testEpochDominates() {
        XCTAssertLessThan(DebianVersion("9.9")!, DebianVersion("1:0.1")!)
        XCTAssertLessThan(DebianVersion("1.0")!, DebianVersion("2:0")!)
    }

    func testLettersSortBeforeNonLetters() {
        // '.' (order 46+256) sorts after letters, so 1.0a < 1.0.1 in dpkg terms?
        // dpkg: non-digit part compares byte by byte with letters < other chars.
        XCTAssertLessThan(DebianVersion("1.0a")!, DebianVersion("1.0+")!)
        XCTAssertLessThan(DebianVersion("1.0~~")!, DebianVersion("1.0~~a")!)
        XCTAssertLessThan(DebianVersion("1.0~a")!, DebianVersion("1.0~b")!)
    }

    func testMissingRevisionIsEquivalentToZeroRevision() {
        // Debian policy: absence of a debian_revision is equivalent to `0`.
        XCTAssertEqual(DebianVersion("1.0"), DebianVersion("1.0-0"))
        XCTAssertFalse(DebianVersion("1.0")! < DebianVersion("1.0-0")!)
        XCTAssertFalse(DebianVersion("1.0-0")! < DebianVersion("1.0")!)
        XCTAssertGreaterThan(DebianVersion("1.0-1")!, DebianVersion("1.0")!)
        // Numeric digit runs: 1.00 == 1.0, 1.01 == 1.1.
        XCTAssertEqual(DebianVersion("1.00"), DebianVersion("1.0"))
        XCTAssertEqual(DebianVersion("1.01"), DebianVersion("1.1"))
        XCTAssertNotEqual(DebianVersion("1.0"), DebianVersion("1.0.0"))
    }

    func testEqualityAndHashingAreConsistentWithOrdering() {
        let variants: [DebianVersion] = ["1.0", "1.0-0", "0:1.0", "1.00", "1.0-00"].compactMap(DebianVersion.init)
        let set = Set(variants)
        XCTAssertEqual(set.count, 1, "All spellings of 1.0 must hash and compare equal")
        XCTAssertEqual(DebianVersion("2:1.0"), DebianVersion("2:1.0-0"))
        XCTAssertNotEqual(DebianVersion("1:1.0"), DebianVersion("1.0"))
        XCTAssertNotEqual(Set([DebianVersion("1.0")!, DebianVersion("1.0.0")!]).count, 1)
    }

    func testSortingMatchesDpkgExpectations() {
        let raw = ["1.0~rc1", "1.0", "1.0-1", "1.0-2", "1.1", "1.10", "2.0", "1:0.1", "1.0~~", "0.0.1", "1.0-0"]
        let sorted = raw.compactMap(DebianVersion.init).sorted().map(\.description)
        XCTAssertEqual(sorted, ["0.0.1", "1.0~~", "1.0~rc1", "1.0", "1.0-0", "1.0-1", "1.0-2", "1.1", "1.10", "2.0", "1:0.1"])
    }

    func testCodableRoundTrip() throws {
        let version = DebianVersion("1.2-3")!
        let data = try JSONEncoder().encode(version)
        let decoded = try JSONDecoder().decode(DebianVersion.self, from: data)
        XCTAssertEqual(decoded, version)
        XCTAssertEqual(decoded.description, "1.2-3")
    }
}
