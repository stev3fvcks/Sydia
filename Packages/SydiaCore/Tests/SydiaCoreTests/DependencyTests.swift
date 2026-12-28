import XCTest
@testable import SydiaCore

final class DependencyTests: XCTestCase {
    func testParsesVersionedAlternative() throws {
        let alternative = try XCTUnwrap(DependencyAlternative("libfoo:any (>= 1.2-1) [amd64] <!nocheck>"))
        XCTAssertEqual(alternative.name, "libfoo")
        XCTAssertEqual(alternative.architectureQualifier, "any")
        XCTAssertEqual(alternative.constraint?.relation, .greaterThanOrEqual)
        XCTAssertEqual(alternative.constraint?.version.description, "1.2-1")
        XCTAssertEqual(alternative.description, "libfoo:any (>= 1.2-1)")
    }

    func testParsesLegacyRelationTokens() throws {
        XCTAssertEqual(try XCTUnwrap(DependencyAlternative("foo (< 2.0)")).constraint?.relation, .lessThanOrEqual)
        XCTAssertEqual(try XCTUnwrap(DependencyAlternative("foo (> 2.0)")).constraint?.relation, .greaterThanOrEqual)
        XCTAssertEqual(try XCTUnwrap(DependencyAlternative("foo (<< 2.0)")).constraint?.relation, .lessThan)
        XCTAssertEqual(try XCTUnwrap(DependencyAlternative("foo (>> 2.0)")).constraint?.relation, .greaterThan)
        XCTAssertEqual(try XCTUnwrap(DependencyAlternative("foo (= 2.0)")).constraint?.relation, .equal)
    }

    func testFieldParserSplitsCommasAndAlternatives() {
        let dependencies = Dependency.parseList("firmware (>= 3.0) | com.example.firmware, libfoo:any (<< 2.0~b1) [iphoneos-arm64], plain")
        XCTAssertEqual(dependencies.count, 3)
        XCTAssertEqual(dependencies[0].alternatives.map(\.name), ["firmware", "com.example.firmware"])
        XCTAssertEqual(dependencies[0].alternatives[0].constraint?.relation, .greaterThanOrEqual)
        XCTAssertEqual(dependencies[1].alternatives.first?.architectureQualifier, "any")
        XCTAssertEqual(dependencies[1].alternatives.first?.constraint?.version.description, "2.0~b1")
        XCTAssertEqual(dependencies[2].names, ["plain"])
        XCTAssertEqual(dependencies.map(\.description), ["firmware (>= 3.0) | com.example.firmware", "libfoo:any (<< 2.0~b1)", "plain"])
    }

    func testEmptyAndMalformedInputs() {
        XCTAssertTrue(Dependency.parseList("").isEmpty)
        XCTAssertTrue(Dependency.parseList("   , ,").isEmpty)
        XCTAssertNil(Dependency(""))
        XCTAssertNil(Dependency("|"))
        XCTAssertNil(Dependency("foo (>= )"))
        XCTAssertNil(Dependency("foo (invalid 1.0)"))
    }

    func testConstraintSatisfaction() {
        let required = VersionConstraint(relation: .greaterThanOrEqual, version: DebianVersion("1.2")!)
        XCTAssertTrue(required.isSatisfied(by: DebianVersion("1.2")!))
        XCTAssertTrue(required.isSatisfied(by: DebianVersion("1.10")!))
        XCTAssertFalse(required.isSatisfied(by: DebianVersion("1.2~rc1")!))
        XCTAssertFalse(required.isSatisfied(by: DebianVersion("1.1.9")!))
    }
}
