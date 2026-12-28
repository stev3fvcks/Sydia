import Foundation

/// A section with the number of unique packages it contains.
public struct SectionSummary: Sendable, Hashable, Codable, Identifiable {
    public let name: String
    public let count: Int
    public var id: String { name }

    public init(name: String, count: Int) {
        self.name = name
        self.count = count
    }
}

/// The merged, queryable view of every package version from every enabled
/// repository.
///
/// Records are grouped by lowercased package name and ordered best-first:
/// architecture preference first, then version descending, then source order.
public struct PackageCatalog: Sendable, Codable {
    public let preferredArchitecture: String
    public let legacyArchitectures: [String]
    private var byName: [String: [PackageRecord]]

    public init(
        records: [PackageRecord] = [],
        preferredArchitecture: String = Platform.preferredArchitecture,
        legacyArchitectures: [String] = Platform.legacyArchitectures
    ) {
        self.preferredArchitecture = preferredArchitecture
        self.legacyArchitectures = legacyArchitectures

        let allowed = Set([preferredArchitecture, Platform.universalArchitecture] + legacyArchitectures)
        var groups: [String: [(record: PackageRecord, order: Int)]] = [:]
        for (index, record) in records.enumerated() where allowed.contains(record.architecture) {
            groups[record.name.lowercased(), default: []].append((record, index))
        }

        var indexed: [String: [PackageRecord]] = [:]
        for (key, entries) in groups {
            let ranked = entries.sorted { lhs, rhs in
                let leftRank = Self.architectureRank(lhs.record.architecture, preferred: preferredArchitecture, legacy: legacyArchitectures)
                let rightRank = Self.architectureRank(rhs.record.architecture, preferred: preferredArchitecture, legacy: legacyArchitectures)
                if leftRank != rightRank { return leftRank < rightRank }
                if lhs.record.version != rhs.record.version { return lhs.record.version > rhs.record.version }
                return lhs.order < rhs.order
            }
            var seen = Set<String>()
            var deduplicated: [PackageRecord] = []
            for entry in ranked {
                let key = "\(entry.record.architecture)|\(entry.record.versionString)"
                if seen.insert(key).inserted {
                    deduplicated.append(entry.record)
                }
            }
            indexed[key] = deduplicated
        }
        self.byName = indexed
    }

    // MARK: - Basic queries

    public var isEmpty: Bool { byName.isEmpty }
    public var uniquePackageCount: Int { byName.count }
    public var totalRecordCount: Int { byName.values.reduce(0) { $0 + $1.count } }

    /// The best record for every package name, sorted by display title.
    public var allPackages: [PackageRecord] {
        byName.values.compactMap(\.first).sorted {
            $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
        }
    }

    /// Every known version of a package, best-first.
    public func versions(of name: String) -> [PackageRecord] {
        byName[name.lowercased()] ?? []
    }

    /// The best candidate for a package name, or `nil` when unknown.
    public func best(named name: String) -> PackageRecord? {
        versions(of: name).first
    }

    /// Whether `name` appears in the catalog under any version.
    public func contains(_ name: String) -> Bool {
        byName[name.lowercased()] != nil
    }

    // MARK: - Sections

    public var sections: [SectionSummary] {
        var counts: [String: Int] = [:]
        for record in byName.values.compactMap(\.first) {
            counts[record.sectionName, default: 0] += 1
        }
        return counts.map { SectionSummary(name: $0.key, count: $0.value) }
            .sorted { lhs, rhs in
                if lhs.count != rhs.count { return lhs.count > rhs.count }
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }
    }

    public func packages(inSection section: String) -> [PackageRecord] {
        byName.values.compactMap(\.first)
            .filter { $0.sectionName == section }
            .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }

    // MARK: - Search

    /// Tokenized, case-insensitive search across name, title, synopsis,
    /// description, section and tags. Results are ranked by match quality.
    public func search(_ query: String) -> [PackageRecord] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !needle.isEmpty else { return [] }
        let tokens = needle.split(whereSeparator: { $0.isWhitespace }).map(String.init)

        var matches: [(record: PackageRecord, score: Int)] = []
        for record in byName.values.compactMap(\.first) {
            let haystack = [
                record.name,
                record.title,
                record.synopsis,
                record.longDescription ?? "",
                record.sectionName,
                record.tags.joined(separator: " "),
            ].joined(separator: "\n").lowercased()

            guard tokens.allSatisfy({ haystack.contains($0) }) else { continue }

            let name = record.name.lowercased()
            let title = record.title.lowercased()
            let score: Int
            if name == needle || title == needle {
                score = 0
            } else if name.hasPrefix(needle) {
                score = 1
            } else if title.hasPrefix(needle) {
                score = 2
            } else if name.contains(needle) {
                score = 3
            } else if title.contains(needle) || record.synopsis.lowercased().contains(needle) {
                score = 4
            } else {
                score = 5
            }
            matches.append((record, score))
        }

        return matches.sorted { lhs, rhs in
            if lhs.score != rhs.score { return lhs.score < rhs.score }
            let titleOrder = lhs.record.title.localizedCaseInsensitiveCompare(rhs.record.title)
            if titleOrder != .orderedSame { return titleOrder == .orderedAscending }
            return lhs.record.name < rhs.record.name
        }.map(\.record)
    }

    // MARK: - Dependency candidate lookup

    /// Finds the best package (real or virtual provider) satisfying a
    /// dependency alternative. Real packages are preferred over virtual
    /// providers when architecture and version are otherwise equal.
    public func bestCandidate(matching alternative: DependencyAlternative) -> PackageRecord? {
        var candidates: [PackageRecord] = []
        var seen = Set<String>()

        if let named = byName[alternative.name.lowercased()] {
            for record in named where record.satisfies(alternative) {
                if seen.insert(record.id).inserted { candidates.append(record) }
            }
        }
        for records in byName.values {
            for record in records where record.satisfies(alternative) {
                if seen.insert(record.id).inserted { candidates.append(record) }
            }
        }
        guard !candidates.isEmpty else { return nil }

        // `min(by:)` picks the candidate for which no other candidate ranks
        // better; the closure answers "is lhs the better candidate?".
        return candidates.min { lhs, rhs in
            let leftRank = Self.architectureRank(lhs.architecture, preferred: preferredArchitecture, legacy: legacyArchitectures)
            let rightRank = Self.architectureRank(rhs.architecture, preferred: preferredArchitecture, legacy: legacyArchitectures)
            if leftRank != rightRank { return leftRank < rightRank }
            let leftIsReal = lhs.name.caseInsensitiveCompare(alternative.name) == .orderedSame
            let rightIsReal = rhs.name.caseInsensitiveCompare(alternative.name) == .orderedSame
            if leftIsReal != rightIsReal { return leftIsReal }
            if lhs.version != rhs.version { return lhs.version > rhs.version }
            return lhs.id < rhs.id
        }
    }

    static func architectureRank(_ architecture: String, preferred: String, legacy: [String]) -> Int {
        if architecture == preferred { return 0 }
        if architecture == Platform.universalArchitecture { return 1 }
        if let index = legacy.firstIndex(of: architecture) { return 2 + index }
        return 100
    }
}
