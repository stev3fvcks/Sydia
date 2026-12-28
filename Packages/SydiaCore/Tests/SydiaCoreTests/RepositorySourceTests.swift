import XCTest
@testable import SydiaCore

final class RepositorySourceTests: XCTestCase {
    func testParsesOneLineAndDeb822Entries() throws {
        let oneLine = RepositorySource.parse(try Fixture.text("Sources", "sample"))
        let deb822Sources = RepositorySource.parse(try Fixture.text("Sources.deb822", "sample"))
        XCTAssertEqual(oneLine.count, 3)
        XCTAssertEqual(deb822Sources.count, 2)
        let sources = oneLine + deb822Sources

        let chariz = sources[0]
        XCTAssertEqual(chariz.uri, "https://repo.chariz.com")
        XCTAssertEqual(chariz.suite, "./")
        XCTAssertTrue(chariz.isFlat)
        XCTAssertEqual(chariz.baseURL?.absoluteString, "https://repo.chariz.com/")
        XCTAssertEqual(chariz.host, "repo.chariz.com")

        let procursus = sources[1]
        XCTAssertEqual(procursus.uri, "https://apt.procurs.us")
        XCTAssertEqual(procursus.suite, "3000")
        XCTAssertEqual(procursus.components, ["main"])
        XCTAssertFalse(procursus.isFlat)
        XCTAssertEqual(procursus.architectures, ["iphoneos-arm64"])

        let example = sources[2]
        XCTAssertEqual(example.uri, "https://example.org/debian")
        XCTAssertEqual(example.suite, "bookworm")
        XCTAssertEqual(example.components, ["main", "contrib"])
        XCTAssertEqual(example.signedBy, "/usr/share/keyrings/example.gpg")
        XCTAssertEqual(example.indexPathRoot?.absoluteString, "https://example.org/debian/dists/bookworm/")

        let deb822 = sources[3]
        XCTAssertEqual(deb822.uri, "https://repo.example.com")
        XCTAssertEqual(deb822.suite, "stable")
        XCTAssertEqual(deb822.components, ["main", "non-free"])
        XCTAssertEqual(deb822.label, "Example Repo")
        XCTAssertEqual(deb822.architectures, ["iphoneos-arm64"])
        XCTAssertTrue(deb822.isEnabled)

        let flatDeb822 = sources[4]
        XCTAssertEqual(flatDeb822.uri, "https://flat.example.com")
        XCTAssertEqual(flatDeb822.suite, "./")
        XCTAssertTrue(flatDeb822.isFlat)
    }

    func testReleaseURLsAndFlatLayout() {
        let flat = RepositorySource(uri: "https://flat.example.com/", suite: "./")
        XCTAssertEqual(flat.releaseURLs.map(\.absoluteString), ["https://flat.example.com/InRelease", "https://flat.example.com/Release"])
        XCTAssertEqual(flat.indexPathRoot?.absoluteString, "https://flat.example.com/")

        let dists = RepositorySource(uri: "https://apt.example.com", suite: "stable", components: ["main"])
        XCTAssertEqual(dists.releaseURLs.map(\.absoluteString), [
            "https://apt.example.com/dists/stable/InRelease",
            "https://apt.example.com/dists/stable/Release",
        ])
        XCTAssertEqual(dists.indexPathRoot?.absoluteString, "https://apt.example.com/dists/stable/")
    }

    func testURIValidation() {
        XCTAssertEqual(RepositorySource.normalizeURI(" https://example.com/ "), "https://example.com")
        XCTAssertEqual(RepositorySource.normalizeURI("https://example.com/repo///"), "https://example.com/repo")
        XCTAssertNil(RepositorySource.normalizeURI(""))
        XCTAssertNil(RepositorySource.normalizeURI("ftp://example.com"))
        XCTAssertNil(RepositorySource.normalizeURI("file:///etc/passwd"))
        XCTAssertNil(RepositorySource.normalizeURI("https://"))
        XCTAssertNil(RepositorySource.normalizeURI("https://exa mple.com"))
        XCTAssertNil(RepositorySource.normalizeURI("example.com"))
    }

    func testCleartextHTTPIsOnlyAllowedForLoopback() throws {
        // Remote repositories must use HTTPS; plain HTTP is a local-dev-only exception.
        XCTAssertNil(RepositorySource.normalizeURI("http://example.com/repo"))
        XCTAssertNil(RepositorySource.normalizeURI("http://192.168.1.20:8787"))
        XCTAssertEqual(RepositorySource.normalizeURI("http://127.0.0.1:8787/"), "http://127.0.0.1:8787")
        XCTAssertEqual(RepositorySource.normalizeURI("http://localhost:8787/"), "http://localhost:8787")
        XCTAssertEqual(RepositorySource.normalizeURI("http://[::1]:8787/"), "http://[::1]:8787")
        let local = try XCTUnwrap(RepositorySource.parseLine("deb http://127.0.0.1:8787/main stable main"))
        XCTAssertNotNil(local.baseURL)
        XCTAssertNil(
            RepositorySource.parseLine("deb http://repo.example.com/ ./"),
            "Remote HTTP sources are rejected even when pasted as one-line entries"
        )
    }

    func testOneLineParserRejectsNonBinaryLines() {
        XCTAssertNil(RepositorySource.parseLine(""))
        XCTAssertNil(RepositorySource.parseLine("# deb https://example.com/ ./"))
        XCTAssertNil(RepositorySource.parseLine("deb-src https://example.com/ stable main"))
        XCTAssertNil(RepositorySource.parseLine("deb https://example.com/"))
        XCTAssertNil(RepositorySource.parseLine("deb [arch=amd64 https://example.com/ ./"))
        XCTAssertNil(RepositorySource.parseLine("rpm https://example.com/ ./"))
    }

    func testOneLineParserReadsOptions() throws {
        let source = try XCTUnwrap(RepositorySource.parseLine("deb [arch=iphoneos-arm64,iphoneos-arm enabled=no signed-by=/keys/a.gpg X-Repolib-Name=\"My Repo\"] https://example.com/ stable main contrib"))
        XCTAssertEqual(source.architectures, ["iphoneos-arm64", "iphoneos-arm"])
        XCTAssertFalse(source.isEnabled)
        XCTAssertEqual(source.signedBy, "/keys/a.gpg")
        XCTAssertEqual(source.label, "My Repo")
        XCTAssertEqual(source.components, ["main", "contrib"])
    }

    func testDeb822RoundTrip() throws {
        let original = RepositorySource(
            uri: "https://apt.example.com/",
            suite: "3000",
            components: ["main", "testing"],
            isEnabled: true,
            signedBy: "/key.gpg",
            architectures: ["iphoneos-arm64"],
            label: "Example"
        )
        let text = original.toDeb822()
        XCTAssertTrue(text.contains("Types: deb"))
        XCTAssertTrue(text.contains("Suites: 3000"))
        XCTAssertTrue(text.contains("Components: main testing"))
        let parsed = RepositorySource.parseDeb822(text)
        XCTAssertEqual(parsed.count, 1)
        XCTAssertEqual(parsed[0].uri, original.uri)
        XCTAssertEqual(parsed[0].suite, original.suite)
        XCTAssertEqual(parsed[0].components, original.components)
        XCTAssertEqual(parsed[0].signedBy, original.signedBy)
        XCTAssertEqual(parsed[0].architectures, original.architectures)
    }

    func testDeb822ExpandsSuitesAndSkipsDisabledEntries() {
        let text = """
        Types: deb
        URIs: https://one.example.com/ https://two.example.com/
        Suites: stable testing
        Components: main

        Types: deb
        URIs: https://disabled.example.com/
        Suites: ./
        Enabled: no

        Types: deb-src
        URIs: https://source.example.com/
        Suites: stable
        """
        let parsed = RepositorySource.parseDeb822(text)
        XCTAssertEqual(parsed.count, 4)
        XCTAssertEqual(Set(parsed.map(\.uri)), ["https://one.example.com", "https://two.example.com"])
        XCTAssertEqual(Set(parsed.map(\.suite)), ["stable", "testing"])
    }

    func testDefaultSources() {
        let defaults = DefaultSources.make()
        XCTAssertEqual(defaults.count, 5)
        XCTAssertEqual(Set(defaults.map(\.id)).count, 5)
        XCTAssertTrue(defaults.allSatisfy(\.isBuiltIn))
        XCTAssertTrue(defaults.allSatisfy { $0.baseURL != nil })
        XCTAssertEqual(defaults.map(\.displayLabel), ["Sydia", "Chariz", "Havoc", "ElleKit", "Procursus"])
        XCTAssertEqual(defaults.first?.uri, "https://repo.sydia.dev")
        XCTAssertFalse(defaults.first?.isFlat ?? true, "the official repository is a dists repository served at the host root")
        XCTAssertEqual(DefaultSources.make().map(\.id), defaults.map(\.id), "Default IDs must be deterministic for cache reuse")
        // The documented sources.list text parses to the same repositories.
        let reparsed = RepositorySource.parse(DefaultSources.sourceListText)
        XCTAssertEqual(reparsed.map(\.uri), defaults.map(\.uri))
        XCTAssertEqual(reparsed.map(\.suite), defaults.map(\.suite))
        XCTAssertEqual(reparsed.map(\.components), defaults.map(\.components))
    }
}
