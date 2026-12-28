import XCTest
@testable import SydiaCore

final class ReleaseFileTests: XCTestCase {
    func testParsesReleaseSample() throws {
        let release = try XCTUnwrap(ReleaseFile.parse(try Fixture.text("Release", "sample")))
        XCTAssertEqual(release.origin, "Example Repo")
        XCTAssertEqual(release.label, "Example")
        XCTAssertEqual(release.displayName, "Example")
        XCTAssertEqual(release.suite, "stable")
        XCTAssertEqual(release.codename, "example")
        XCTAssertEqual(release.architectures, ["iphoneos-arm", "iphoneos-arm64"])
        XCTAssertEqual(release.components, ["main"])
        XCTAssertNotNil(release.date)
        XCTAssertNotNil(release.validUntil)
        XCTAssertEqual(release.date?.timeIntervalSince1970 ?? 0, 1_798_481_479, accuracy: 0.001)
    }

    func testMergesChecksumSectionsByPath() throws {
        let release = try XCTUnwrap(ReleaseFile.parse(try Fixture.text("Release", "sample")))
        let gz = try XCTUnwrap(release.entry(at: "Packages.gz"))
        XCTAssertEqual(gz.size, 12)
        XCTAssertEqual(gz.md5, "0cc175b9c0f1b6a831c399e269772661")
        XCTAssertNil(gz.sha256)

        let arch = try XCTUnwrap(release.entry(at: "main/binary-iphoneos-arm64/Packages.gz"))
        XCTAssertEqual(arch.size, 12)
        XCTAssertNil(arch.md5)
        XCTAssertEqual(arch.sha256, "a948904f2f0f479b8f8197694b30184b0d2ed1c1cd2a1ec0fb85d299a192a447")

        let plain = try XCTUnwrap(release.entry(at: "main/binary-iphoneos-arm64/Packages"))
        XCTAssertEqual(plain.size, 44)
        XCTAssertEqual(plain.md5, "2aae6c35c94fcfb415dbe95f408b9ce9")
        XCTAssertNil(plain.sha256)
        XCTAssertEqual(release.entries.count, 3)
    }

    func testParsesClearsignedInRelease() throws {
        let text = try Fixture.text("InRelease", "sample")
        let payload = try XCTUnwrap(ReleaseFile.parseClearsigned(text))
        XCTAssertTrue(payload.hasPrefix("Origin: Signed Repo"))
        let release = try XCTUnwrap(ReleaseFile.parse(text, clearsigned: true))
        XCTAssertEqual(release.origin, "Signed Repo")
        XCTAssertEqual(release.architectures, ["iphoneos-arm64"])
        XCTAssertEqual(release.entry(at: "Packages.gz")?.sha256, "ad93d2cc5325d462d1ba01fc153d44cf03da06ec6a307bbe3b4f638804d6c28c")
        XCTAssertEqual(release.entry(at: "Packages.gz")?.size, 723)
    }

    func testMalformedClearsignedReturnsNil() {
        XCTAssertNil(ReleaseFile.parseClearsigned("not signed"))
        XCTAssertNil(ReleaseFile.parse("not signed", clearsigned: true))
        XCTAssertNil(ReleaseFile.parse(""))
        XCTAssertNil(ReleaseFile.parseClearsigned("-----BEGIN PGP SIGNED MESSAGE-----\nHash: SHA256\n"))
    }

    func testDateParsing() {
        XCTAssertNotNil(ReleaseFile.parseDate("Mon, 28 Dec 2026 18:11:19 +0000"))
        XCTAssertNotNil(ReleaseFile.parseDate("Mon, 28 Dec 2026 18:11:19 UTC"))
        XCTAssertNil(ReleaseFile.parseDate("yesterday"))
    }
}
