import XCTest
@testable import SydiaCore

final class ControlStanzaTests: XCTestCase {
    func testParsesMultipleStanzasAndFoldedDescription() throws {
        let stanzas = ControlStanza.parse(try Fixture.text("Packages", "sample"))
        XCTAssertEqual(stanzas.count, 6)

        let alpha = stanzas[0]
        XCTAssertEqual(alpha["Package"], "com.example.alpha")
        XCTAssertEqual(alpha["Version"], "1.2.0-1")
        XCTAssertEqual(alpha["Description"], "The Alpha tweak\nA longer description for the Alpha tweak.\n\nIt has a second paragraph.")
        XCTAssertEqual(alpha.singleLine("Tag"), "purpose::extension, role::enduser")
    }

    func testFieldLookupIsCaseInsensitive() throws {
        var stanza = try XCTUnwrap(ControlStanza.parseSingle("Package: demo\nVersion: 1.0\nMD5sum: abc\n"))
        XCTAssertEqual(stanza["package"], "demo")
        XCTAssertEqual(stanza["PACKAGE"], "demo")
        XCTAssertEqual(stanza["MD5SUM"], "abc")
        XCTAssertNil(stanza["Missing"])

        stanza["Version"] = "2.0"
        XCTAssertEqual(stanza["version"], "2.0")
        stanza["Version"] = nil
        XCTAssertNil(stanza["version"])
    }

    func testFoldedDependencyValueIsCollapsedBySingleLine() {
        let text = """
        Package: demo
        Version: 1.0
        Depends: libfoo (>= 1.0),
         libbar | baz,
         qux
        Description: Short
         Long line one
         .
         Long line two
        """
        let stanza = ControlStanza.parseSingle(text)!
        XCTAssertEqual(stanza.singleLine("Depends"), "libfoo (>= 1.0), libbar | baz, qux")
        XCTAssertEqual(stanza["Depends"], "libfoo (>= 1.0),\nlibbar | baz,\nqux")
        XCTAssertEqual(stanza.singleLine("Description"), "Short Long line one Long line two")
    }

    func testCommentsAndCRLFHandling() {
        let text = "# comment\r\nPackage: demo\r\nVersion: 1.0\r\n\r\n# another\r\nPackage: second\r\nVersion: 2.0\r\n"
        let stanzas = ControlStanza.parse(text)
        XCTAssertEqual(stanzas.map { $0["Package"] }, ["demo", "second"])
    }

    func testSerializationRoundTrip() {
        let original = ControlStanza(fields: [
            .init(name: "Package", value: "demo"),
            .init(name: "Description", value: "Short\nLong paragraph\n\nSecond paragraph"),
            .init(name: "Depends", value: "libfoo (>= 1.0), libbar"),
        ])
        let serialized = original.serialized()
        XCTAssertEqual(serialized, "Package: demo\nDescription: Short\n Long paragraph\n .\n Second paragraph\nDepends: libfoo (>= 1.0), libbar")
        let reparsed = ControlStanza.parseSingle(serialized)
        XCTAssertEqual(reparsed, original)
    }

    func testLenientLinesWithoutColonBecomeContinuations() {
        let stanza = ControlStanza.parseSingle("Package: demo\nVersion: 1.0\nDepends: foo,\n bar\n")
        XCTAssertEqual(stanza?.singleLine("Depends"), "foo, bar")
    }
}
