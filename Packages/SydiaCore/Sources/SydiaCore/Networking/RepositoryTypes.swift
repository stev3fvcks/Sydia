import Foundation

/// Errors surfaced by repository access and index parsing.
public enum RepositoryError: Error, LocalizedError, Sendable, Equatable {
    case invalidURL(String)
    case httpStatus(Int, url: String)
    case parsingFailed(String)
    case indexNotFound(String)
    case checksumMismatch(path: String)
    case decompressionFailed(String)
    case installerUnavailable
    case commandFailed(String)

    public var errorDescription: String? {
        switch self {
        case .invalidURL(let value):
            return "Invalid repository URL: \(value)"
        case .httpStatus(let code, let url):
            return "Server returned HTTP \(code) for \(url)"
        case .parsingFailed(let detail):
            return "Could not parse repository data: \(detail)"
        case .indexNotFound(let source):
            return "No package index was found at \(source)"
        case .checksumMismatch(let path):
            return "Checksum verification failed for \(path)"
        case .decompressionFailed(let detail):
            return "Could not decompress \(detail)"
        case .installerUnavailable:
            return "No compatible package installer is available on this device"
        case .commandFailed(let detail):
            return "Command failed: \(detail)"
        }
    }
}

/// The outcome of refreshing one repository.
public struct SourceRefreshResult: Sendable, Codable {
    public let sourceID: UUID
    public let sourceName: String
    public let release: ReleaseFile?
    public let records: [PackageRecord]
    public let changes: SourceChanges
    public let refreshedAt: Date
    /// True when the server answered `304 Not Modified` and cached data was kept.
    public let fromCache: Bool

    public init(
        sourceID: UUID,
        sourceName: String,
        release: ReleaseFile?,
        records: [PackageRecord],
        changes: SourceChanges,
        refreshedAt: Date,
        fromCache: Bool
    ) {
        self.sourceID = sourceID
        self.sourceName = sourceName
        self.release = release
        self.records = records
        self.changes = changes
        self.refreshedAt = refreshedAt
        self.fromCache = fromCache
    }
}
