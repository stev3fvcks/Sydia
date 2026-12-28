import Foundation

/// A repository entry, equivalent to one line in APT's `sources.list` or one
/// stanza in a deb822 `.sources` file.
public struct RepositorySource: Sendable, Hashable, Codable, Identifiable {
    public var id: UUID
    /// Base URI without a trailing slash, e.g. `https://repo.chariz.com`.
    public var uri: String
    /// Distribution suite (e.g. `stable`, `3000`), or `./` for flat repositories.
    public var suite: String
    public var components: [String]
    public var isEnabled: Bool
    public var signedBy: String?
    public var architectures: [String]?
    /// User-facing fallback label, used until the repository's `Release` is read.
    public var label: String?
    public var isBuiltIn: Bool

    public init(
        id: UUID = UUID(),
        uri: String,
        suite: String = "./",
        components: [String] = [],
        isEnabled: Bool = true,
        signedBy: String? = nil,
        architectures: [String]? = nil,
        label: String? = nil,
        isBuiltIn: Bool = false
    ) {
        self.id = id
        self.uri = RepositorySource.normalizeURI(uri) ?? uri
        self.suite = suite.isEmpty ? "./" : suite
        self.components = components
        self.isEnabled = isEnabled
        self.signedBy = signedBy
        self.architectures = architectures
        self.label = label
        self.isBuiltIn = isBuiltIn
    }

    // MARK: - Derived properties

    public var baseURL: URL? {
        guard let normalized = RepositorySource.normalizeURI(uri) else { return nil }
        return URL(string: normalized + "/")
    }

    public var host: String {
        baseURL?.host ?? uri
    }

    public var isFlat: Bool {
        let trimmed = suite.trimmingCharacters(in: .whitespaces)
        return trimmed == "./" || trimmed == "." || trimmed.isEmpty
    }

    public var displayLabel: String {
        if let label, !label.isEmpty { return label }
        return host
    }

    public var displayURI: String {
        uri.replacingOccurrences(of: "https://", with: "").replacingOccurrences(of: "http://", with: "")
    }

    /// Directory that `Release` file entry paths are relative to.
    public var indexPathRoot: URL? {
        guard let baseURL else { return nil }
        if isFlat { return baseURL }
        return baseURL.appendingPathComponent("dists", isDirectory: true)
            .appendingPathComponent(suite, isDirectory: true)
    }

    /// Candidate `InRelease` / `Release` URLs in fetch order.
    public var releaseURLs: [URL] {
        guard let root = indexPathRoot else { return [] }
        return [root.appendingPathComponent("InRelease"), root.appendingPathComponent("Release")]
    }

    /// Repository icon URL (Cydia convention: `CydiaIcon.png` at the base).
    public var iconURL: URL? {
        baseURL?.appendingPathComponent(Platform.repositoryIconName)
    }

    public func isSameRepository(as other: RepositorySource) -> Bool {
        uri.caseInsensitiveCompare(other.uri) == .orderedSame
            && suite.caseInsensitiveCompare(other.suite) == .orderedSame
            && components == other.components
    }

    // MARK: - Normalization

    /// Normalizes a repository URI.
    ///
    /// HTTPS is required for remote repositories. Plain HTTP is accepted only
    /// for loopback hosts (local development and testing), so credentials and
    /// package contents are never fetched in cleartext over a network.
    public static func normalizeURI(_ raw: String) -> String? {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, !value.contains(where: { $0.isWhitespace }) else { return nil }
        while value.hasSuffix("/") { value.removeLast() }
        guard let components = URLComponents(string: value),
              let scheme = components.scheme?.lowercased(),
              scheme == "https" || scheme == "http",
              let host = components.host, !host.isEmpty
        else { return nil }
        if scheme == "http", !isLoopbackHost(host) { return nil }
        return value
    }

    static func isLoopbackHost(_ host: String) -> Bool {
        let normalized = host.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        return normalized == "localhost" || normalized == "127.0.0.1" || normalized == "::1"
    }

    // MARK: - Parsing

    /// Parses either deb822 `.sources` text or APT one-line `sources.list` entries.
    public static func parse(_ text: String) -> [RepositorySource] {
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
        if normalized.contains("Types:") || normalized.contains("URIs:") || normalized.contains("Suites:") {
            return parseDeb822(normalized)
        }
        return normalized.split(separator: "\n").compactMap { parseLine(String($0)) }
    }

    /// Parses a single `deb [options] uri suite [components...]` line.
    /// Returns `nil` for comments, blank lines, `deb-src` entries and invalid lines.
    public static func parseLine(_ line: String, isBuiltIn: Bool = false) -> RepositorySource? {
        var text = line.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty, !text.hasPrefix("#") else { return nil }

        let tokens = tokenize(text)
        guard let first = tokens.first else { return nil }

        if first == "deb" {
            text = String(text.dropFirst(first.count))
        } else {
            return nil
        }

        var options: [String: String] = [:]
        let remainder = text.trimmingCharacters(in: .whitespaces)
        var rest: String
        if remainder.hasPrefix("[") {
            guard let close = remainder.firstIndex(of: "]") else { return nil }
            let optionText = String(remainder[remainder.index(after: remainder.startIndex)..<close])
            for token in tokenize(optionText) {
                if let equals = token.firstIndex(of: "=") {
                    let key = String(token[..<equals]).lowercased()
                    let value = String(token[token.index(after: equals)...])
                    options[key] = value
                } else {
                    options[token.lowercased()] = ""
                }
            }
            rest = String(remainder[remainder.index(after: close)...]).trimmingCharacters(in: .whitespaces)
        } else {
            rest = remainder
        }

        let arguments = tokenize(rest)
        guard arguments.count >= 2 else { return nil }
        let uri = arguments[0]
        guard normalizeURI(uri) != nil else { return nil }
        let suite = arguments[1]
        let components = arguments.count > 2 ? Array(arguments[2...]) : []

        var architectures: [String]?
        if let arch = options["arch"] {
            let list = arch.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            if !list.isEmpty { architectures = list }
        }
        let enabled = options["enabled"].map { !["no", "false", "0"].contains($0.lowercased()) } ?? true
        let label = options["x-repolib-name"].flatMap { $0.nilIfBlank }

        return RepositorySource(
            uri: uri,
            suite: suite,
            components: components,
            isEnabled: enabled,
            signedBy: options["signed-by"].flatMap { $0.nilIfBlank },
            architectures: architectures,
            label: label,
            isBuiltIn: isBuiltIn
        )
    }

    /// Parses a deb822 `.sources` document into one source per URI × suite pair.
    public static func parseDeb822(_ text: String, isBuiltIn: Bool = false) -> [RepositorySource] {
        var result: [RepositorySource] = []
        for stanza in ControlStanza.parse(text) {
            let types = (stanza.singleLine("Types") ?? "deb").split(separator: " ").map(String.init)
            guard types.contains("deb") || types.isEmpty else { continue }
            let uris = (stanza.singleLine("URIs") ?? "")
                .split(separator: " ").map(String.init).filter { !$0.isEmpty }
            guard !uris.isEmpty else { continue }
            var suites = (stanza.singleLine("Suites") ?? "").split(separator: " ").map(String.init).filter { !$0.isEmpty }
            if suites.isEmpty { suites = ["./"] }
            let components = (stanza.singleLine("Components") ?? "").split(separator: " ").map(String.init)
            let architectures = (stanza.singleLine("Architectures") ?? "").split(separator: " ").map(String.init)
            let signedBy = stanza.singleLine("Signed-By")
            if let enabled = stanza["Enabled"], ["no", "false", "0"].contains(enabled.trimmingCharacters(in: .whitespaces).lowercased()) {
                continue
            }

            for uri in uris {
                guard normalizeURI(uri) != nil else { continue }
                for suite in suites {
                    result.append(RepositorySource(
                        uri: uri,
                        suite: suite,
                        components: components,
                        isEnabled: true,
                        signedBy: signedBy,
                        architectures: architectures.isEmpty ? nil : architectures,
                        label: stanza.singleLine("X-Repolib-Name"),
                        isBuiltIn: isBuiltIn
                    ))
                }
            }
        }
        return result
    }

    /// Serializes the source as a deb822 `.sources` stanza.
    public func toDeb822() -> String {
        var lines = ["Types: deb", "URIs: \(uri)", "Suites: \(suite)"]
        if !components.isEmpty { lines.append("Components: \(components.joined(separator: " "))") }
        lines.append("Enabled: \(isEnabled ? "yes" : "no")")
        if let architectures, !architectures.isEmpty { lines.append("Architectures: \(architectures.joined(separator: " "))") }
        if let signedBy, !signedBy.isEmpty { lines.append("Signed-By: \(signedBy)") }
        return lines.joined(separator: "\n")
    }

    private static func tokenize(_ text: String) -> [String] {
        var tokens: [String] = []
        var current = ""
        var quote: Character?
        for character in text {
            if let activeQuote = quote {
                if character == activeQuote { quote = nil } else { current.append(character) }
            } else if character == "\"" || character == "'" {
                quote = character
            } else if character.isWhitespace {
                if !current.isEmpty { tokens.append(current); current = "" }
            } else {
                current.append(character)
            }
        }
        if !current.isEmpty { tokens.append(current) }
        return tokens
    }
}
