import XCTest
@testable import SydiaCore

final class PackageRecordTests: XCTestCase {
    func testParsesSampleIndex() throws {
        let records = try Fixture.sampleRecords()
        XCTAssertEqual(records.count, 6)

        let alpha = try XCTUnwrap(records.first { $0.name == "com.example.alpha" })
        XCTAssertEqual(alpha.title, "Alpha")
        XCTAssertEqual(alpha.versionString, "1.2.0-1")
        XCTAssertEqual(alpha.architecture, "iphoneos-arm64")
        XCTAssertEqual(alpha.section, "Tweaks")
        XCTAssertEqual(alpha.synopsis, "The Alpha tweak")
        XCTAssertEqual(alpha.longDescription, "A longer description for the Alpha tweak.\n\nIt has a second paragraph.")
        XCTAssertEqual(alpha.maintainer, "Example Maintainer <alpha@example.com>")
        XCTAssertEqual(alpha.author, "Example Author <author@example.com>")
        XCTAssertEqual(alpha.homepage, "https://example.com/alpha")
        XCTAssertEqual(alpha.depiction, "https://example.com/depiction/alpha")
        XCTAssertEqual(alpha.iconURL, "https://example.com/icon/alpha.png")
        XCTAssertEqual(alpha.installedSizeKiB, 2048)
        XCTAssertEqual(alpha.downloadSize, 512000)
        XCTAssertEqual(alpha.tags, ["purpose::extension", "role::enduser"])
        XCTAssertEqual(alpha.sha256?.count, 64)
        XCTAssertEqual(alpha.depends.first?.description, "com.example.beta (>= 2.0)")
        XCTAssertEqual(alpha.preDepends.first?.description, "com.example.core")
        XCTAssertEqual(alpha.conflicts.first?.names, ["com.example.legacy"])
        XCTAssertEqual(alpha.replaces.first?.names, ["com.example.legacy"])
        XCTAssertEqual(alpha.provides.first?.description, "com.example.virtual-alpha (= 1.0)")
        XCTAssertEqual(alpha.downloadURL?.absoluteString, "https://example.test/pool/alpha_1.2.0-1_iphoneos-arm64.deb")
        XCTAssertEqual(alpha.sectionName, "Tweaks")
        XCTAssertFalse(alpha.isEssential)
    }

    func testEssentialFlag() throws {
        let records = try Fixture.sampleRecords()
        let core = try XCTUnwrap(records.first { $0.name == "com.example.core" })
        XCTAssertTrue(core.isEssential)
    }

    func testRelativeAndNonHTTPIcons() {
        let relative = ControlStanza(fields: [
            .init(name: "Package", value: "demo"),
            .init(name: "Version", value: "1.0"),
            .init(name: "Architecture", value: "iphoneos-arm64"),
            .init(name: "Icon", value: "icons/demo.png"),
        ])
        let record = PackageRecord(stanza: relative, baseURL: URL(string: "https://repo.test/")!)
        XCTAssertEqual(record?.iconURL, "https://repo.test/icons/demo.png")

        let fileIcon = ControlStanza(fields: [
            .init(name: "Package", value: "demo"),
            .init(name: "Version", value: "1.0"),
            .init(name: "Architecture", value: "iphoneos-arm64"),
            .init(name: "Icon", value: "file:///var/mobile/demo.png"),
        ])
        XCTAssertNil(PackageRecord(stanza: fileIcon, baseURL: URL(string: "https://repo.test/")!)?.iconURL)
    }

    func testInvalidStanzasAreSkipped() {
        func stanza(_ fields: [(String, String)]) -> ControlStanza {
            ControlStanza(fields: fields.map { .init(name: $0.0, value: $0.1) })
        }
        XCTAssertNil(PackageRecord(stanza: stanza([("Package", "demo"), ("Architecture", "iphoneos-arm64")])))
        XCTAssertNil(PackageRecord(stanza: stanza([("Package", "demo"), ("Version", "1.0")])))
        XCTAssertNil(PackageRecord(stanza: stanza([("Package", "demo"), ("Version", "not a version"), ("Architecture", "iphoneos-arm64")])))
        XCTAssertNil(PackageRecord(stanza: ControlStanza()))
    }

    func testDependencySatisfactionByRealName() throws {
        let records = try Fixture.sampleRecords()
        let beta = try XCTUnwrap(records.first { $0.name == "com.example.beta" })
        XCTAssertTrue(beta.satisfies(try XCTUnwrap(DependencyAlternative("com.example.beta (>= 2.0)"))))
        XCTAssertTrue(beta.satisfies(try XCTUnwrap(DependencyAlternative("com.example.beta (= 2.1)"))))
        XCTAssertFalse(beta.satisfies(try XCTUnwrap(DependencyAlternative("com.example.beta (>= 2.2)"))))
        XCTAssertFalse(beta.satisfies(try XCTUnwrap(DependencyAlternative("com.example.beta (<< 2.1)"))))
    }

    func testDependencySatisfactionByProvides() throws {
        let records = try Fixture.sampleRecords()
        let alpha = try XCTUnwrap(records.first { $0.name == "com.example.alpha" })
        let unversioned = try XCTUnwrap(DependencyAlternative("com.example.virtual-alpha"))
        let matching = try XCTUnwrap(DependencyAlternative("com.example.virtual-alpha (= 1.0)"))
        let nonMatching = try XCTUnwrap(DependencyAlternative("com.example.virtual-alpha (>= 2.0)"))
        XCTAssertTrue(alpha.satisfies(unversioned))
        XCTAssertTrue(alpha.satisfies(matching))
        XCTAssertFalse(alpha.satisfies(nonMatching))
    }

    func testUnversionedProvideDoesNotSatisfyVersionedDependency() throws {
        let provider = PackageRecord(stanza: ControlStanza(fields: [
            .init(name: "Package", value: "provider"),
            .init(name: "Version", value: "1.0"),
            .init(name: "Architecture", value: "iphoneos-arm64"),
            .init(name: "Provides", value: "virtual-lib"),
        ]))!
        XCTAssertTrue(provider.satisfies(try XCTUnwrap(DependencyAlternative("virtual-lib"))))
        XCTAssertFalse(provider.satisfies(try XCTUnwrap(DependencyAlternative("virtual-lib (>= 1.0)"))))
    }
}
