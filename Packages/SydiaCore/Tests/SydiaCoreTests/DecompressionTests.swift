import XCTest
@testable import SydiaCore

final class DecompressionTests: XCTestCase {
    func testFormatDetection() {
        XCTAssertEqual(IndexDecompressor.format(forPath: "Packages.gz"), .gzip)
        XCTAssertEqual(IndexDecompressor.format(forPath: "main/binary-iphoneos-arm64/Packages.GZ"), .gzip)
        XCTAssertEqual(IndexDecompressor.format(forPath: "Packages.xz"), .xz)
        XCTAssertEqual(IndexDecompressor.format(forPath: "Packages"), .identity)
        XCTAssertEqual(IndexDecompressor.format(forPath: "Packages.bz2"), .identity)
    }

    func testIdentityPassthrough() throws {
        let input = Data("Package: demo\n".utf8)
        XCTAssertEqual(try IndexDecompressor.decompress(input, path: "Packages"), input)
    }

    func testGunzipsFixture() throws {
        let plain = try Fixture.data("Packages", "sample")
        let compressed = try Fixture.data("Packages", "sample.gz")
        let decoded = try IndexDecompressor.decompress(compressed, path: "Packages.gz")
        XCTAssertEqual(decoded, plain)
        XCTAssertEqual(PackagesIndex.parse(data: decoded).count, 6)
    }

    func testUnxzsFixture() throws {
        let plain = try Fixture.data("Packages", "sample")
        let compressed = try Fixture.data("Packages", "sample.xz")
        let decoded = try IndexDecompressor.decompress(compressed, path: "Packages.xz")
        XCTAssertEqual(decoded, plain)
        XCTAssertEqual(PackagesIndex.parse(data: decoded).count, 6)
    }

    func testEmptyInputReturnsEmpty() throws {
        XCTAssertEqual(try IndexDecompressor.decompress(Data(), path: "Packages.gz"), Data())
        XCTAssertEqual(try IndexDecompressor.decompress(Data(), path: "Packages.xz"), Data())
    }

    func testCorruptGzipThrows() {
        let garbage = Data("this is definitely not gzip".utf8)
        XCTAssertThrowsError(try IndexDecompressor.decompress(garbage, path: "Packages.gz")) { error in
            guard case RepositoryError.decompressionFailed = error else {
                return XCTFail("Unexpected error: \(error)")
            }
        }
    }

    func testCorruptXZThrows() {
        let garbage = Data("this is definitely not xz".utf8)
        XCTAssertThrowsError(try IndexDecompressor.decompress(garbage, path: "Packages.xz")) { error in
            guard case RepositoryError.decompressionFailed = error else {
                return XCTFail("Unexpected error: \(error)")
            }
        }
    }

    func testTruncatedGzipThrows() throws {
        let compressed = try Fixture.data("Packages", "sample.gz")
        let truncated = compressed.prefix(compressed.count / 2)
        XCTAssertThrowsError(try IndexDecompressor.decompress(Data(truncated), path: "Packages.gz"))
    }
}
