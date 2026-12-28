import Foundation

/// Parses APT `Packages` index documents into package records.
public enum PackagesIndex {
    public static func parse(_ text: String, sourceID: UUID? = nil, baseURL: URL? = nil) -> [PackageRecord] {
        ControlStanza.parse(text).compactMap {
            PackageRecord(stanza: $0, sourceID: sourceID, baseURL: baseURL)
        }
    }

    public static func parse(data: Data, sourceID: UUID? = nil, baseURL: URL? = nil) -> [PackageRecord] {
        parse(String(decoding: data, as: UTF8.self), sourceID: sourceID, baseURL: baseURL)
    }
}
