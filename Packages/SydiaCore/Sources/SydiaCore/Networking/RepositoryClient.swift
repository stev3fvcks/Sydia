import CryptoKit
import Foundation

/// Fetches, verifies, decompresses and parses APT repositories.
///
/// The client supports both flat repositories (`deb URL ./`, one `Packages`
/// index at the root) and dists repositories (`deb URL suite component`, index
/// at `dists/suite/component/binary-arch/Packages`). When a `Release` /
/// `InRelease` file is available it is treated as the source of truth for which
/// index files exist and for verifying their size and checksum before parsing.
public struct RepositoryClient: Sendable {
    public let http: any HTTPClient
    public let cache: SourceIndexCache

    public init(http: any HTTPClient = URLSessionHTTPClient(), cacheDirectory: URL) {
        self.http = http
        self.cache = SourceIndexCache(directory: cacheDirectory)
    }

    // MARK: - Cache access

    /// Returns every cached source index (used for instant offline launch).
    public func loadCached() async -> [SourceRefreshResult] {
        await cache.loadAll().map { cached in
            SourceRefreshResult(
                sourceID: cached.sourceID,
                sourceName: cached.release?.displayName ?? "Repository",
                release: cached.release,
                records: cached.records,
                changes: .empty,
                refreshedAt: cached.refreshedAt,
                fromCache: true
            )
        }
    }

    public func cachedResult(for sourceID: UUID) async -> SourceRefreshResult? {
        guard let cached = await cache.load(sourceID: sourceID) else { return nil }
        return SourceRefreshResult(
            sourceID: cached.sourceID,
            sourceName: cached.release?.displayName ?? "Repository",
            release: cached.release,
            records: cached.records,
            changes: .empty,
            refreshedAt: cached.refreshedAt,
            fromCache: true
        )
    }

    public func removeCached(sourceID: UUID) async {
        await cache.remove(sourceID: sourceID)
    }

    public func cacheSize() async -> Int {
        await cache.totalBytes()
    }

    // MARK: - Refresh

    public func refresh(
        _ source: RepositorySource,
        architectures: [String] = Platform.allArchitectures,
        now: Date = Date()
    ) async throws -> SourceRefreshResult {
        guard let base = source.baseURL else {
            throw RepositoryError.invalidURL(source.uri)
        }
        let cached = await cache.load(sourceID: source.id)

        // 1. Release metadata (InRelease first, then Release), honouring ETags.
        var release: ReleaseFile?
        var releaseETag: String?
        var releaseURLString: String?
        var notModified = false

        for url in source.releaseURLs {
            var headers: [String: String] = [:]
            if let cached, let etag = cached.releaseETag, cached.releaseURL == url.absoluteString {
                headers["If-None-Match"] = etag
            }
            let response = try await http.get(url, headers: headers)

            if response.statusCode == 304, let cached, cached.releaseURL == url.absoluteString {
                notModified = true
                break
            }
            if response.statusCode == 200 {
                let text = String(decoding: response.body, as: UTF8.self)
                let parsed: ReleaseFile?
                if url.lastPathComponent == "InRelease" {
                    if let payload = ReleaseFile.parseClearsigned(text) {
                        parsed = ReleaseFile.parse(payload)
                    } else {
                        parsed = nil
                    }
                } else {
                    parsed = ReleaseFile.parse(text)
                }
                guard let parsed else {
                    throw RepositoryError.parsingFailed("Malformed \(url.lastPathComponent) at \(url.absoluteString)")
                }
                release = parsed
                releaseETag = response.headers["etag"]
                releaseURLString = url.absoluteString
                break
            }
            if response.statusCode == 404 || response.statusCode == 410 {
                continue
            }
            throw RepositoryError.httpStatus(response.statusCode, url: url.absoluteString)
        }

        if notModified, let cached {
            return SourceRefreshResult(
                sourceID: source.id,
                sourceName: releaseName(release: cached.release, source: source),
                release: cached.release,
                records: cached.records,
                changes: .empty,
                refreshedAt: cached.refreshedAt,
                fromCache: true
            )
        }

        // 2. Fetch and parse the package index (or indexes).
        let allowedArchitectures = Set(architectures + [Platform.universalArchitecture])
        var records: [PackageRecord] = []
        var fetchedIndex = false

        if source.isFlat {
            let candidates = ["Packages.gz", "Packages.xz", "Packages"]
            if let payload = try await fetchIndex(baseDirectory: base, candidates: candidates, release: release) {
                fetchedIndex = true
                records = PackagesIndex.parse(
                    String(decoding: payload.data, as: UTF8.self),
                    sourceID: source.id,
                    baseURL: base
                )
            }
        } else if let root = source.indexPathRoot {
            let components = source.components.isEmpty ? ["main"] : source.components
            var chosenArchitectures = architectures
            if let release, !release.architectures.isEmpty {
                chosenArchitectures = architectures.filter { release.architectures.contains($0) }
            }
            if chosenArchitectures.isEmpty {
                chosenArchitectures = [architectures.first ?? Platform.preferredArchitecture]
            }

            for component in components {
                for architecture in chosenArchitectures {
                    let prefix = "\(component)/binary-\(architecture)/"
                    let candidates = ["\(prefix)Packages.gz", "\(prefix)Packages.xz", "\(prefix)Packages"]
                    if let payload = try await fetchIndex(baseDirectory: root, candidates: candidates, release: release) {
                        fetchedIndex = true
                        records.append(contentsOf: PackagesIndex.parse(
                            String(decoding: payload.data, as: UTF8.self),
                            sourceID: source.id,
                            baseURL: base
                        ))
                        break // one architecture per component
                    }
                }
            }
        } else {
            throw RepositoryError.invalidURL(source.uri)
        }

        guard fetchedIndex else {
            throw RepositoryError.indexNotFound(source.displayURI)
        }

        records = records.filter { allowedArchitectures.contains($0.architecture) }

        // 3. Compute changes against the previous snapshot and update the cache.
        let catalog = PackageCatalog(records: records)
        let snapshot = ChangeLog.snapshot(of: records)
        var sections: [String: String] = [:]
        for record in catalog.allPackages {
            sections[record.name.lowercased()] = record.sectionName
        }
        let changes: SourceChanges
        if let cached {
            changes = ChangeLog.diff(previous: cached.snapshot, current: snapshot, sections: sections)
        } else {
            changes = .empty // First import is not a "change".
        }

        await cache.save(SourceIndexCache.CachedSource(
            sourceID: source.id,
            release: release,
            releaseETag: releaseETag,
            releaseURL: releaseURLString,
            refreshedAt: now,
            records: records,
            snapshot: snapshot
        ))

        return SourceRefreshResult(
            sourceID: source.id,
            sourceName: releaseName(release: release, source: source),
            release: release,
            records: records,
            changes: changes,
            refreshedAt: now,
            fromCache: false
        )
    }

    // MARK: - Index helpers

    private struct IndexPayload {
        let path: String
        let data: Data
    }

    private func fetchIndex(
        baseDirectory: URL,
        candidates: [String],
        release: ReleaseFile?
    ) async throws -> IndexPayload? {
        // If the Release file lists checksummed entries, those are authoritative:
        // only try formats the repository actually advertises.
        let ordered: [String]
        if let release {
            let listed = candidates.filter { release.entry(at: $0) != nil }
            ordered = listed.isEmpty ? candidates : listed
        } else {
            ordered = candidates
        }

        for path in ordered {
            guard let url = URL(string: path, relativeTo: baseDirectory)?.absoluteURL else { continue }
            let response = try await http.get(url, headers: [:])

            if response.statusCode == 404 || response.statusCode == 410 {
                continue
            }
            guard response.statusCode == 200 else {
                throw RepositoryError.httpStatus(response.statusCode, url: url.absoluteString)
            }
            if let entry = release?.entry(at: path) {
                try Self.verify(response.body, against: entry, path: path)
            }
            let decoded = try IndexDecompressor.decompress(response.body, path: path)
            return IndexPayload(path: path, data: decoded)
        }
        return nil
    }

    /// Verifies the downloaded index against the strongest hash the Release
    /// file provides.
    static func verify(_ data: Data, against entry: ReleaseFile.Entry, path: String) throws {
        if let expectedSize = entry.size, expectedSize != data.count {
            throw RepositoryError.checksumMismatch(path: path)
        }
        if let expected = entry.sha256 {
            let actual = hexDigest(SHA256.hash(data: data))
            guard actual == expected.lowercased() else {
                throw RepositoryError.checksumMismatch(path: path)
            }
        } else if let expected = entry.sha1 {
            let actual = hexDigest(Insecure.SHA1.hash(data: data))
            guard actual == expected.lowercased() else {
                throw RepositoryError.checksumMismatch(path: path)
            }
        } else if let expected = entry.md5 {
            let actual = hexDigest(Insecure.MD5.hash(data: data))
            guard actual == expected.lowercased() else {
                throw RepositoryError.checksumMismatch(path: path)
            }
        }
    }

    private static func hexDigest<D: Sequence>(_ digest: D) -> String where D.Element == UInt8 {
        digest.map { String(format: "%02x", $0) }.joined()
    }

    private func releaseName(release: ReleaseFile?, source: RepositorySource) -> String {
        release?.displayName ?? source.label ?? source.host
    }
}
