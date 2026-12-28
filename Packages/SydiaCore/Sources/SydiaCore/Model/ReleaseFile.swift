import Foundation

/// A parsed APT `Release` / `InRelease` file.
public struct ReleaseFile: Sendable, Hashable, Codable {
    /// One entry from the checksum sections (`MD5Sum`, `SHA1`, `SHA256`, `SHA512`).
    public struct Entry: Sendable, Hashable, Codable {
        public let path: String
        public let size: Int?
        public let sha256: String?
        public let sha1: String?
        public let md5: String?
    }

    public var origin: String?
    public var label: String?
    public var suite: String?
    public var codename: String?
    public var version: String?
    public var releaseDescription: String?
    public var architectures: [String]
    public var components: [String]
    public var date: Date?
    public var validUntil: Date?
    public var entries: [Entry]

    public var displayName: String {
        label ?? origin ?? codename ?? suite ?? "Repository"
    }

    public func entry(at path: String) -> Entry? {
        entries.first { $0.path == path }
    }

    public init?(stanza: ControlStanza) {
        guard !stanza.isEmpty else { return nil }
        self.origin = stanza["Origin"]?.nilIfBlank
        self.label = stanza["Label"]?.nilIfBlank
        self.suite = stanza["Suite"]?.nilIfBlank
        self.codename = stanza["Codename"]?.nilIfBlank
        self.version = stanza["Version"]?.nilIfBlank
        self.releaseDescription = stanza["Description"]?.nilIfBlank
        self.architectures = (stanza.singleLine("Architectures") ?? "")
            .split(separator: " ").map(String.init)
        self.components = (stanza.singleLine("Components") ?? "")
            .split(separator: " ").map(String.init)
        self.date = stanza.singleLine("Date").flatMap(ReleaseFile.parseDate)
        self.validUntil = stanza.singleLine("Valid-Until").flatMap(ReleaseFile.parseDate)
        self.entries = ReleaseFile.parseEntries(from: stanza)
    }

    private static func parseEntries(from stanza: ControlStanza) -> [Entry] {
        struct Builder {
            var size: Int?
            var sha256: String?
            var sha1: String?
            var md5: String?
        }
        var builders: [String: Builder] = [:]
        var order: [String] = []

        func record(_ field: String, hash: String, into builder: inout Builder) {
            switch field {
            case "MD5Sum": builder.md5 = hash
            case "SHA1": builder.sha1 = hash
            case "SHA256": builder.sha256 = hash
            default: break
            }
        }

        for field in ["MD5Sum", "SHA1", "SHA256"] {
            guard let raw = stanza[field] else { continue }
            for line in raw.split(separator: "\n") {
                let parts = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
                guard parts.count >= 3 else { continue }
                let hash = String(parts[0]).lowercased()
                let size = Int(parts[1])
                let path = parts[2...].joined(separator: " ")
                if builders[path] == nil { order.append(path) }
                var builder = builders[path] ?? Builder()
                record(field, hash: hash, into: &builder)
                if let size { builder.size = size }
                builders[path] = builder
            }
        }

        return order.compactMap { path in
            guard let builder = builders[path] else { return nil }
            return Entry(path: path, size: builder.size, sha256: builder.sha256, sha1: builder.sha1, md5: builder.md5)
        }
    }

    static func parseDate(_ raw: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        for format in ["EEE, dd MMM yyyy HH:mm:ss Z", "EEE, dd MMM yyyy HH:mm:ss zzz"] {
            formatter.dateFormat = format
            if let date = formatter.date(from: raw) { return date }
        }
        return nil
    }

    // MARK: - Clearsigned InRelease

    /// Extracts the signed payload from a PGP clearsigned document.
    ///
    /// Note: this only unwraps the armor. Cryptographic verification of the
    /// signature is not yet implemented; index integrity is checked against the
    /// hashes in the payload instead.
    public static func parseClearsigned(_ text: String) -> String? {
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let lines = normalized.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        guard let begin = lines.firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == "-----BEGIN PGP SIGNED MESSAGE-----" }) else {
            return nil
        }
        var index = begin + 1
        // Skip armor headers (Hash:, ...) until the blank separator line.
        while index < lines.count, !lines[index].trimmingCharacters(in: .whitespaces).isEmpty {
            index += 1
        }
        guard index < lines.count else { return nil }
        index += 1
        var payload: [String] = []
        while index < lines.count {
            let line = lines[index]
            if line.trimmingCharacters(in: .whitespaces) == "-----BEGIN PGP SIGNATURE-----" { break }
            payload.append(line)
            index += 1
        }
        guard !payload.isEmpty else { return nil }
        return payload.joined(separator: "\n")
    }

    public static func parse(_ text: String, clearsigned: Bool = false) -> ReleaseFile? {
        let body = clearsigned ? parseClearsigned(text) : text
        guard let body, let stanza = ControlStanza.parseSingle(body) else { return nil }
        return ReleaseFile(stanza: stanza)
    }
}
