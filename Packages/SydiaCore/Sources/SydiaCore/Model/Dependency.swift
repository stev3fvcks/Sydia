import Foundation

/// A Debian version relation as written in dependency fields.
public enum VersionRelation: String, Sendable, Hashable, Codable, CaseIterable {
    case lessThan = "<<"
    case lessThanOrEqual = "<="
    case equal = "="
    case greaterThanOrEqual = ">="
    case greaterThan = ">>"

    public func isSatisfied(by candidate: DebianVersion, comparedTo required: DebianVersion) -> Bool {
        switch self {
        case .lessThan: return candidate < required
        case .lessThanOrEqual: return candidate <= required
        case .equal: return candidate == required
        case .greaterThanOrEqual: return candidate >= required
        case .greaterThan: return candidate > required
        }
    }

    /// Parses a relation token, accepting the deprecated `<` and `>` spellings
    /// as `<=` and `>=` per Debian policy.
    public static func parse(_ token: String) -> VersionRelation? {
        switch token {
        case "<<": return .lessThan
        case "<", "<=": return .lessThanOrEqual
        case "=": return .equal
        case ">=": return .greaterThanOrEqual
        case ">>": return .greaterThan
        case ">": return .greaterThanOrEqual
        default: return nil
        }
    }
}

/// A version constraint such as `(>= 1.2-1)`.
public struct VersionConstraint: Sendable, Hashable, Codable, CustomStringConvertible {
    public let relation: VersionRelation
    public let version: DebianVersion

    public init(relation: VersionRelation, version: DebianVersion) {
        self.relation = relation
        self.version = version
    }

    public func isSatisfied(by candidate: DebianVersion) -> Bool {
        relation.isSatisfied(by: candidate, comparedTo: version)
    }

    public var description: String {
        "(\(relation.rawValue) \(version))"
    }
}

/// One branch of an alternative dependency (`foo (>= 1.0)` in `foo | bar`).
public struct DependencyAlternative: Sendable, Hashable, Codable, CustomStringConvertible {
    public let name: String
    public let constraint: VersionConstraint?
    public let architectureQualifier: String?

    public init(name: String, constraint: VersionConstraint? = nil, architectureQualifier: String? = nil) {
        self.name = name
        self.constraint = constraint
        self.architectureQualifier = architectureQualifier
    }

    public init?(_ raw: String) {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }

        // Strip architecture restrictions such as `[amd64]`.
        if let bracket = text.firstIndex(of: "[") {
            text = String(text[..<bracket]).trimmingCharacters(in: .whitespaces)
        }
        guard !text.isEmpty else { return nil }

        var constraint: VersionConstraint?
        if let open = text.firstIndex(of: "(") {
            guard let close = text[open...].firstIndex(of: ")") else { return nil }
            let body = text[text.index(after: open)..<close].trimmingCharacters(in: .whitespaces)
            let parts = body.split(whereSeparator: { $0.isWhitespace })
            guard parts.count == 2,
                  let relation = VersionRelation.parse(String(parts[0])),
                  let version = DebianVersion(String(parts[1]))
            else { return nil }
            constraint = VersionConstraint(relation: relation, version: version)
            // Anything after the closing parenthesis (build profiles such as
            // `<!nocheck>`) is irrelevant for runtime dependency resolution.
            text = String(text[..<open]).trimmingCharacters(in: .whitespaces)
        } else if let angle = text.firstIndex(of: "<") {
            // Build profiles without a version constraint: `foo <!nocheck>`.
            text = String(text[..<angle]).trimmingCharacters(in: .whitespaces)
        }

        var qualifier: String?
        if let colon = text.firstIndex(of: ":") {
            let suffix = String(text[text.index(after: colon)...])
            text = String(text[..<colon])
            if !suffix.isEmpty { qualifier = suffix }
        }

        let name = text.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, !name.contains(where: { $0.isWhitespace }) else { return nil }

        self.name = name
        self.constraint = constraint
        self.architectureQualifier = qualifier
    }

    public var description: String {
        var result = name
        if let architectureQualifier { result += ":\(architectureQualifier)" }
        if let constraint { result += " \(constraint)" }
        return result
    }
}

/// A dependency clause: one or more alternatives joined by `|`.
public struct Dependency: Sendable, Hashable, Codable, CustomStringConvertible {
    public let alternatives: [DependencyAlternative]

    public init(alternatives: [DependencyAlternative]) {
        self.alternatives = alternatives
    }

    public init?(_ raw: String) {
        let alternatives = raw.split(separator: "|").compactMap { DependencyAlternative(String($0)) }
        guard !alternatives.isEmpty else { return nil }
        self.alternatives = alternatives
    }

    /// Parses a comma-separated dependency field (`Depends`, `Conflicts`, ...).
    public static func parseList(_ raw: String) -> [Dependency] {
        raw.split(separator: ",").compactMap { Dependency(String($0)) }
    }

    public var names: [String] { alternatives.map(\.name) }

    public var description: String {
        alternatives.map(\.description).joined(separator: " | ")
    }
}
