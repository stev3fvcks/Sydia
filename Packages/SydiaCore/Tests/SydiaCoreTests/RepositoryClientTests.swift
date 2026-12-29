import CryptoKit
import XCTest
@testable import SydiaCore

private struct MockHTTPClient: HTTPClient {
    var routes: [String: HTTPResponse]

    func get(
        _ url: URL,
        headers: [String: String],
        completion: @escaping @Sendable (Result<HTTPResponse, Error>) -> Void
    ) {
        completion(.success(response(for: url, headers: headers)))
    }

    private func response(for url: URL, headers: [String: String]) -> HTTPResponse {
        guard let response = routes[url.absoluteString] else {
            return HTTPResponse(statusCode: 404, body: Data("not found".utf8), url: url)
        }
        if response.statusCode == 200,
           let etag = response.headers["etag"],
           let requested = headers["If-None-Match"],
           requested == etag {
            return HTTPResponse(statusCode: 304, headers: response.headers, body: Data(), url: url)
        }
        return response
    }
}

final class RepositoryClientTests: XCTestCase {
    private var cacheDirectory: URL!

    override func setUpWithError() throws {
        cacheDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("sydia-tests-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: cacheDirectory)
    }

    private func makeClient(_ routes: [String: HTTPResponse]) -> RepositoryClient {
        RepositoryClient(http: MockHTTPClient(routes: routes), cacheDirectory: cacheDirectory)
    }

    private func sha256Hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private func releaseText(entries: [(path: String, data: Data)], label: String = "Example") -> String {
        var lines = [
            "Origin: Example",
            "Label: \(label)",
            "Suite: stable",
            "Architectures: iphoneos-arm iphoneos-arm64",
            "Components: main",
            "SHA256:",
        ]
        for entry in entries {
            lines.append(" \(sha256Hex(entry.data)) \(entry.data.count) \(entry.path)")
        }
        return lines.joined(separator: "\n") + "\n"
    }

    private func ok(_ body: Data, headers: [String: String] = [:]) -> HTTPResponse {
        HTTPResponse(statusCode: 200, headers: headers, body: body)
    }

    // MARK: - Flat repositories

    func testFlatRefreshWithReleaseAndXZIndex() async throws {
        let xz = try Fixture.data("Packages", "sample.xz")
        let release = releaseText(entries: [(path: "Packages.xz", data: xz)])
        let client = makeClient([
            "https://flat.test/InRelease": HTTPResponse(statusCode: 404),
            "https://flat.test/Release": ok(Data(release.utf8), headers: ["etag": "\"v1\""]),
            "https://flat.test/Packages.xz": ok(xz),
        ])
        let source = RepositorySource(uri: "https://flat.test/", suite: "./", label: "Flat")
        let result = try await client.refresh(source, now: Date(timeIntervalSince1970: 1_800_000_000))

        XCTAssertEqual(result.sourceName, "Example")
        XCTAssertEqual(result.records.count, 6)
        XCTAssertEqual(result.changes, .empty)
        XCTAssertFalse(result.fromCache)
        XCTAssertEqual(result.refreshedAt, Date(timeIntervalSince1970: 1_800_000_000))
        XCTAssertEqual(result.release?.origin, "Example")
        let alpha = try XCTUnwrap(result.records.first { $0.name == "com.example.alpha" })
        XCTAssertEqual(alpha.sourceID, source.id)
        XCTAssertEqual(alpha.baseURL?.absoluteString, "https://flat.test/")
        XCTAssertEqual(alpha.downloadURL?.absoluteString, "https://flat.test/pool/alpha_1.2.0-1_iphoneos-arm64.deb")
    }

    func testSecondRefreshUsesETagAndCachedRecords() async throws {
        let gz = try Fixture.data("Packages", "sample.gz")
        let release = releaseText(entries: [(path: "Packages.gz", data: gz)])
        let routes: [String: HTTPResponse] = [
            "https://flat.test/InRelease": HTTPResponse(statusCode: 404),
            "https://flat.test/Release": ok(Data(release.utf8), headers: ["etag": "\"v1\""]),
            "https://flat.test/Packages.gz": ok(gz),
        ]
        let source = RepositorySource(uri: "https://flat.test/", suite: "./")
        let client = makeClient(routes)

        let first = try await client.refresh(source)
        XCTAssertFalse(first.fromCache)
        let second = try await client.refresh(source)
        XCTAssertTrue(second.fromCache)
        XCTAssertEqual(second.records.count, 6)
        XCTAssertEqual(second.changes, .empty)
        XCTAssertEqual(second.refreshedAt, first.refreshedAt)
        XCTAssertEqual(second.release?.origin, first.release?.origin)
    }

    func testRefreshComputesChangesWhenIndexChanges() async throws {
        let originalText = try Fixture.text("Packages", "sample")
        let originalData = Data(originalText.utf8)
        let firstRoutes: [String: HTTPResponse] = [
            "https://flat.test/InRelease": HTTPResponse(statusCode: 404),
            "https://flat.test/Release": ok(Data(releaseText(entries: [(path: "Packages", data: originalData)]).utf8)),
            "https://flat.test/Packages": ok(originalData),
        ]
        let source = RepositorySource(uri: "https://flat.test/", suite: "./")

        let first = try await makeClient(firstRoutes).refresh(source)
        XCTAssertEqual(first.changes, .empty, "The first import is not reported as a change")

        // Alpha is upgraded, Gamma is removed, Delta is added.
        var updatedText = originalText.replacingOccurrences(of: "Version: 1.2.0-1", with: "Version: 1.3.0-1")
        let gammaRange = try XCTUnwrap(updatedText.range(of: "Package: com.example.gamma"))
        let coreRange = try XCTUnwrap(updatedText.range(of: "Package: com.example.core"))
        updatedText.removeSubrange(gammaRange.lowerBound..<coreRange.lowerBound)
        updatedText += """

        Package: com.example.delta
        Name: Delta
        Version: 0.1
        Architecture: iphoneos-arm64
        Section: Tweaks
        Description: A brand new package

        """
        let updatedData = Data(updatedText.utf8)
        let secondRoutes: [String: HTTPResponse] = [
            "https://flat.test/InRelease": HTTPResponse(statusCode: 404),
            "https://flat.test/Release": ok(Data(releaseText(entries: [(path: "Packages", data: updatedData)]).utf8)),
            "https://flat.test/Packages": ok(updatedData),
        ]
        let second = try await makeClient(secondRoutes).refresh(source)

        XCTAssertFalse(second.fromCache)
        XCTAssertEqual(second.records.count, 6)
        XCTAssertEqual(second.changes.updated.map(\.name), ["com.example.alpha"])
        XCTAssertEqual(second.changes.updated.first?.fromVersion, "1.2.0-1")
        XCTAssertEqual(second.changes.updated.first?.toVersion, "1.3.0-1")
        XCTAssertEqual(second.changes.updated.first?.section, "Tweaks")
        XCTAssertEqual(second.changes.added.map(\.name), ["com.example.delta"])
        XCTAssertEqual(second.changes.added.first?.toVersion, "0.1")
        XCTAssertEqual(second.changes.removed.map(\.name), ["com.example.gamma"])
        XCTAssertEqual(second.changes.removed.first?.fromVersion, "0.5~beta1")
        XCTAssertEqual(second.records.first { $0.name == "com.example.alpha" }?.versionString, "1.3.0-1")
    }

    func testChecksumMismatchIsRejected() async throws {
        let data = Data("Package: demo\nVersion: 1.0\nArchitecture: iphoneos-arm64\n\n".utf8)
        var release = releaseText(entries: [(path: "Packages", data: data)])
        // Corrupt the recorded hash: replace the real digest with zeros.
        release = release.replacingOccurrences(of: sha256Hex(data), with: String(repeating: "0", count: 64))
        let client = makeClient([
            "https://flat.test/InRelease": HTTPResponse(statusCode: 404),
            "https://flat.test/Release": ok(Data(release.utf8)),
            "https://flat.test/Packages": ok(data),
        ])
        let source = RepositorySource(uri: "https://flat.test/", suite: "./")
        do {
            _ = try await client.refresh(source)
            XCTFail("Expected checksum mismatch")
        } catch let error as RepositoryError {
            XCTAssertEqual(error, .checksumMismatch(path: "Packages"))
        }
    }

    func testSizeMismatchIsRejected() async throws {
        let data = Data("Package: demo\nVersion: 1.0\nArchitecture: iphoneos-arm64\n\n".utf8)
        let release = releaseText(entries: [(path: "Packages", data: data)])
            .replacingOccurrences(of: " \(data.count) Packages", with: " \(data.count + 1) Packages")
        let client = makeClient([
            "https://flat.test/InRelease": HTTPResponse(statusCode: 404),
            "https://flat.test/Release": ok(Data(release.utf8)),
            "https://flat.test/Packages": ok(data),
        ])
        do {
            _ = try await client.refresh(RepositorySource(uri: "https://flat.test/", suite: "./"))
            XCTFail("Expected checksum mismatch")
        } catch let error as RepositoryError {
            XCTAssertEqual(error, .checksumMismatch(path: "Packages"))
        }
    }

    // MARK: - InRelease / dists repositories / fallbacks

    func testClearsignedInReleaseIsPreferred() async throws {
        let gz = try Fixture.data("Packages", "sample.gz")
        let inRelease = try Fixture.text("InRelease", "sample")
        let client = makeClient([
            "https://signed.test/InRelease": ok(Data(inRelease.utf8)),
            "https://signed.test/Packages.gz": ok(gz),
        ])
        let result = try await client.refresh(RepositorySource(uri: "https://signed.test/", suite: "./"))
        XCTAssertEqual(result.sourceName, "Signed Example")
        XCTAssertEqual(result.records.count, 6)
        XCTAssertEqual(result.release?.origin, "Signed Repo")
    }

    func testDistsRepositoryUsesReleaseArchitectureAndComponentPath() async throws {
        let plain = try Fixture.data("Packages", "sample")
        let release = """
        Origin: Dists Example
        Label: Dists
        Suite: stable
        Architectures: iphoneos-arm64
        Components: main
        SHA256:
         \(sha256Hex(plain)) \(plain.count) main/binary-iphoneos-arm64/Packages
        """
        let client = makeClient([
            "https://dists.test/dists/stable/InRelease": HTTPResponse(statusCode: 404),
            "https://dists.test/dists/stable/Release": ok(Data(release.utf8)),
            "https://dists.test/dists/stable/main/binary-iphoneos-arm64/Packages": ok(plain),
            "https://dists.test/Packages": ok(Data("Package: wrong\nVersion: 1.0\nArchitecture: iphoneos-arm64\n\n".utf8)),
        ])
        let source = RepositorySource(uri: "https://dists.test/", suite: "stable", components: ["main"])
        let result = try await client.refresh(source)
        XCTAssertEqual(result.sourceName, "Dists")
        XCTAssertEqual(result.records.count, 6)
        XCTAssertEqual(result.records.first?.name, "com.example.alpha")
    }

    func testFlatRepositoryWithoutReleaseStillWorks() async throws {
        let gz = try Fixture.data("Packages", "sample.gz")
        let client = makeClient([
            "https://norelease.test/Packages.gz": ok(gz),
        ])
        let source = RepositorySource(uri: "https://norelease.test/", suite: "./", label: "No Release")
        let result = try await client.refresh(source)
        XCTAssertNil(result.release)
        XCTAssertEqual(result.sourceName, "No Release")
        XCTAssertEqual(result.records.count, 6)
    }

    func testMissingIndexThrows() async throws {
        let client = makeClient([:])
        do {
            _ = try await client.refresh(RepositorySource(uri: "https://empty.test/", suite: "./"))
            XCTFail("Expected indexNotFound")
        } catch let error as RepositoryError {
            XCTAssertEqual(error, .indexNotFound("empty.test"))
        }
    }

    func testHTTPErrorIsSurfaced() async throws {
        let client = makeClient([
            "https://broken.test/InRelease": HTTPResponse(statusCode: 500),
        ])
        do {
            _ = try await client.refresh(RepositorySource(uri: "https://broken.test/", suite: "./"))
            XCTFail("Expected httpStatus")
        } catch let error as RepositoryError {
            XCTAssertEqual(error, .httpStatus(500, url: "https://broken.test/InRelease"))
        }
    }

    func testInvalidSourceURIThrows() async throws {
        let client = makeClient([:])
        let source = RepositorySource(id: UUID(), uri: "not a uri", suite: "./")
        do {
            _ = try await client.refresh(source)
            XCTFail("Expected invalidURL")
        } catch let error as RepositoryError {
            XCTAssertEqual(error, .invalidURL("not a uri"))
        }
    }

    func testForeignArchitectureRecordsAreFilteredOut() async throws {
        let text = """
        Package: foreign
        Version: 1.0
        Architecture: amd64
        Description: Not for iOS

        Package: native
        Version: 1.0
        Architecture: iphoneos-arm64
        Description: Native

        """
        let data = Data(text.utf8)
        let client = makeClient(["https://arch.test/Packages": ok(data)])
        let result = try await client.refresh(RepositorySource(uri: "https://arch.test/", suite: "./"))
        XCTAssertEqual(result.records.map(\.name), ["native"])
    }

    // MARK: - Cache lifecycle

    func testCacheLoadAndRemoval() async throws {
        let plain = try Fixture.data("Packages", "sample")
        let client = makeClient(["https://cache.test/Packages": ok(plain)])
        let source = RepositorySource(uri: "https://cache.test/", suite: "./")
        _ = try await client.refresh(source)

        let cached = await client.loadCached()
        XCTAssertEqual(cached.count, 1)
        XCTAssertEqual(cached.first?.records.count, 6)
        XCTAssertTrue(cached.first?.fromCache ?? false)

        let direct = await client.cachedResult(for: source.id)
        XCTAssertEqual(direct?.records.count, 6)

        let cacheSize = await client.cacheSize()
        XCTAssertGreaterThan(cacheSize, 0)
        await client.removeCached(sourceID: source.id)
        let afterRemoval = await client.loadCached()
        XCTAssertTrue(afterRemoval.isEmpty)
    }
}
