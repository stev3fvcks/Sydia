import XCTest
@testable import SydiaCore

final class PackageCatalogTests: XCTestCase {
    func testSampleCatalogBasics() throws {
        let records = try Fixture.sampleRecords()
        let catalog = PackageCatalog(records: records)
        XCTAssertEqual(catalog.uniquePackageCount, 6)
        XCTAssertEqual(catalog.totalRecordCount, 6)
        XCTAssertEqual(catalog.allPackages.count, 6)

        let alpha = try XCTUnwrap(catalog.best(named: "com.example.alpha"))
        XCTAssertEqual(alpha.architecture, "iphoneos-arm64")
        XCTAssertEqual(catalog.best(named: "COM.EXAMPLE.ALPHA")?.name, "com.example.alpha")
        XCTAssertNil(catalog.best(named: "does.not.exist"))
        XCTAssertTrue(catalog.contains("com.example.beta"))
        XCTAssertFalse(catalog.contains("nope"))
    }

    func testArchitecturePreferenceAndVersionOrdering() {
        func record(_ name: String, _ version: String, _ arch: String, base: String = "https://one.test/") -> PackageRecord {
            var record = PackageRecord(name: name, version: DebianVersion(version)!, architecture: arch, synopsis: "s", section: "T")
            record.baseURL = URL(string: base)
            return record
        }
        let records = [
            record("tweak", "2.0", "iphoneos-arm"),
            record("tweak", "0.9", "iphoneos-arm64"),
            record("tweak", "0.10", "iphoneos-arm64"),
            record("tweak", "0.10", "iphoneos-arm64", base: "https://two.test/"),
            record("universal", "1.0", "all"),
            record("universal", "1.0", "iphoneos-arm64"),
            record("foreign", "1.0", "amd64"),
        ]
        let catalog = PackageCatalog(records: records)

        let versions = catalog.versions(of: "tweak")
        XCTAssertEqual(versions.map(\.versionString), ["0.10", "0.9", "2.0"])
        XCTAssertEqual(versions.map(\.architecture), ["iphoneos-arm64", "iphoneos-arm64", "iphoneos-arm"])
        // Duplicate (same arch + version) keeps the first source.
        XCTAssertEqual(versions[0].baseURL?.host, "one.test")

        // Native architecture wins over "all" when both exist, and foreign
        // architectures are ignored entirely.
        XCTAssertEqual(catalog.versions(of: "universal").map(\.architecture), ["iphoneos-arm64", "all"])
        XCTAssertNil(catalog.best(named: "foreign"))
        XCTAssertEqual(catalog.uniquePackageCount, 2)
    }

    func testSectionsAndSectionPackages() throws {
        let catalog = PackageCatalog(records: try Fixture.sampleRecords())
        let sections = catalog.sections
        let byName = Dictionary(uniqueKeysWithValues: sections.map { ($0.name, $0.count) })
        XCTAssertEqual(byName["Tweaks"], 4)
        XCTAssertEqual(byName["Libraries"], 1)
        XCTAssertEqual(byName["System"], 1)
        XCTAssertNil(byName["Uncategorized"])
        XCTAssertEqual(sections.reduce(0) { $0 + $1.count }, 6)

        let tweaks = catalog.packages(inSection: "Tweaks").map(\.name)
        XCTAssertEqual(tweaks, ["com.example.alpha", "com.example.armonly", "com.example.beta", "com.example.legacy"])
        XCTAssertTrue(catalog.packages(inSection: "Nope").isEmpty)
    }

    func testSearchRankingAndTokens() throws {
        let catalog = PackageCatalog(records: try Fixture.sampleRecords())
        XCTAssertTrue(catalog.search("").isEmpty)
        XCTAssertTrue(catalog.search("   ").isEmpty)

        XCTAssertEqual(catalog.search("alpha").first?.name, "com.example.alpha")
        let tweakResults = catalog.search("tweak").map(\.name)
        XCTAssertTrue(tweakResults.contains("com.example.alpha"))
        XCTAssertTrue(tweakResults.contains("com.example.beta"))
        XCTAssertTrue(tweakResults.contains("com.example.legacy"))
        XCTAssertFalse(tweakResults.contains("com.example.core"))

        // All tokens must match somewhere: "alpha tweak" matches Alpha only.
        XCTAssertEqual(catalog.search("alpha tweak").map(\.name), ["com.example.alpha"])
        // Tokens spanning name and synopsis: "beta tweak" matches Beta (name + synopsis).
        XCTAssertEqual(catalog.search("beta tweak").map(\.name), ["com.example.beta"])
        // Tag matches.
        XCTAssertEqual(catalog.search("role::enduser").map(\.name), ["com.example.alpha"])
        // Case-insensitive.
        XCTAssertEqual(catalog.search("GAMMA").map(\.name), ["com.example.gamma"])
    }

    func testExactNameBeatsContainsMatches() throws {
        func record(_ name: String, _ synopsis: String) -> PackageRecord {
            PackageRecord(name: name, version: DebianVersion("1.0")!, architecture: "iphoneos-arm64", synopsis: synopsis, section: "S")
        }
        let catalog = PackageCatalog(records: [
            record("foo-extra", "contains foo"),
            record("foo", "exact"),
            record("bar", "mentions foo too"),
        ])
        XCTAssertEqual(catalog.search("foo").map(\.name), ["foo", "foo-extra", "bar"])
    }

    private func alternative(_ raw: String, file: StaticString = #filePath, line: UInt = #line) throws -> DependencyAlternative {
        try XCTUnwrap(DependencyAlternative(raw), "Invalid test alternative: \(raw)", file: file, line: line)
    }

    func testBestCandidateForRealAndVirtualPackages() throws {
        let catalog = PackageCatalog(records: try Fixture.sampleRecords())
        let virtual = try XCTUnwrap(catalog.bestCandidate(matching: alternative("com.example.virtual-alpha (= 1.0)")))
        XCTAssertEqual(virtual.name, "com.example.alpha")
        XCTAssertNil(catalog.bestCandidate(matching: try alternative("com.example.virtual-alpha (= 2.0)")))
        XCTAssertNil(catalog.bestCandidate(matching: try alternative("firmware (>= 3.0)")))
        XCTAssertEqual(catalog.bestCandidate(matching: try alternative("com.example.beta (>= 2.0)"))?.name, "com.example.beta")
    }

    func testBestCandidatePrefersRealNameOverVirtualProvider() throws {
        let real = PackageRecord(name: "libfoo", version: DebianVersion("1.0")!, architecture: "iphoneos-arm64", synopsis: "", section: "S")
        var provider = PackageRecord(name: "other", version: DebianVersion("2.0")!, architecture: "iphoneos-arm64", synopsis: "", section: "S")
        provider.provides = [try XCTUnwrap(Dependency("libfoo (= 1.0)"))]
        let catalog = PackageCatalog(records: [provider, real])
        let chosen = catalog.bestCandidate(matching: try alternative("libfoo (>= 1.0)"))
        XCTAssertEqual(chosen?.name, "libfoo")
    }

    func testCatalogCodableRoundTrip() throws {
        let catalog = PackageCatalog(records: try Fixture.sampleRecords())
        let data = try JSONEncoder().encode(catalog)
        let decoded = try JSONDecoder().decode(PackageCatalog.self, from: data)
        XCTAssertEqual(decoded.uniquePackageCount, catalog.uniquePackageCount)
        XCTAssertEqual(decoded.best(named: "com.example.alpha")?.versionString, "1.2.0-1")
    }
}
