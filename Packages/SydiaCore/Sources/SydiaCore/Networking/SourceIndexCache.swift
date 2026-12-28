import Foundation

/// Disk cache for the last successful refresh of each repository.
///
/// One JSON file per source ID holds the parsed package records, the `Release`
/// metadata, the ETag of the last `Release` response and the snapshot used to
/// compute change sets on the next refresh.
public actor SourceIndexCache {
    public struct CachedSource: Sendable, Codable {
        public var sourceID: UUID
        public var release: ReleaseFile?
        public var releaseETag: String?
        public var releaseURL: String?
        public var refreshedAt: Date
        public var records: [PackageRecord]
        public var snapshot: [String: String]

        public init(
            sourceID: UUID,
            release: ReleaseFile?,
            releaseETag: String?,
            releaseURL: String?,
            refreshedAt: Date,
            records: [PackageRecord],
            snapshot: [String: String]
        ) {
            self.sourceID = sourceID
            self.release = release
            self.releaseETag = releaseETag
            self.releaseURL = releaseURL
            self.refreshedAt = refreshedAt
            self.records = records
            self.snapshot = snapshot
        }
    }

    private let directory: URL

    public init(directory: URL) {
        self.directory = directory
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    public nonisolated var storageDirectory: URL { directory }

    private func fileURL(for sourceID: UUID) -> URL {
        directory.appendingPathComponent("\(sourceID.uuidString).json")
    }

    public func load(sourceID: UUID) -> CachedSource? {
        guard let data = try? Data(contentsOf: fileURL(for: sourceID)) else { return nil }
        return try? JSONDecoder().decode(CachedSource.self, from: data)
    }

    public func save(_ source: CachedSource) {
        let encoder = JSONEncoder()
        guard let data = try? encoder.encode(source) else { return }
        try? data.write(to: fileURL(for: source.sourceID), options: .atomic)
    }

    public func remove(sourceID: UUID) {
        try? FileManager.default.removeItem(at: fileURL(for: sourceID))
    }

    public func loadAll() -> [CachedSource] {
        guard let urls = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else {
            return []
        }
        return urls.compactMap { url in
            guard url.pathExtension == "json", let data = try? Data(contentsOf: url) else { return nil }
            return try? JSONDecoder().decode(CachedSource.self, from: data)
        }
    }

    public func totalBytes() -> Int {
        guard let urls = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.fileSizeKey]) else {
            return 0
        }
        return urls.reduce(0) { total, url in
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            return total + size
        }
    }
}
