import Foundation

/// A package that was added, updated or removed in a repository refresh.
public struct PackageChange: Sendable, Hashable, Codable {
    public let name: String
    public let section: String?
    public let fromVersion: String?
    public let toVersion: String?

    public init(name: String, section: String? = nil, fromVersion: String? = nil, toVersion: String? = nil) {
        self.name = name
        self.section = section
        self.fromVersion = fromVersion
        self.toVersion = toVersion
    }
}

/// The difference between two snapshots of a single repository.
public struct SourceChanges: Sendable, Hashable, Codable {
    public var added: [PackageChange]
    public var updated: [PackageChange]
    public var removed: [PackageChange]

    public init(added: [PackageChange] = [], updated: [PackageChange] = [], removed: [PackageChange] = []) {
        self.added = added
        self.updated = updated
        self.removed = removed
    }

    public static let empty = SourceChanges()

    public var isEmpty: Bool { added.isEmpty && updated.isEmpty && removed.isEmpty }
    public var count: Int { added.count + updated.count + removed.count }
}

/// One line in the Changes feed.
public struct ChangeLogEntry: Sendable, Hashable, Codable, Identifiable {
    public enum Kind: String, Sendable, Hashable, Codable {
        case added
        case updated
        case removed
    }

    public let id: UUID
    public let date: Date
    public let sourceID: UUID
    public let sourceName: String
    public let packageName: String
    public let section: String?
    public let fromVersion: String?
    public let toVersion: String?
    public let kind: Kind

    public init(
        id: UUID = UUID(),
        date: Date,
        sourceID: UUID,
        sourceName: String,
        packageName: String,
        section: String? = nil,
        fromVersion: String? = nil,
        toVersion: String? = nil,
        kind: Kind
    ) {
        self.id = id
        self.date = date
        self.sourceID = sourceID
        self.sourceName = sourceName
        self.packageName = packageName
        self.section = section
        self.fromVersion = fromVersion
        self.toVersion = toVersion
        self.kind = kind
    }
}

public enum ChangeLog {
    /// Builds a snapshot mapping lowercased package name to the best version.
    public static func snapshot(of records: [PackageRecord]) -> [String: String] {
        let catalog = PackageCatalog(records: records)
        var snapshot: [String: String] = [:]
        for record in catalog.allPackages {
            snapshot[record.name.lowercased()] = record.versionString
        }
        return snapshot
    }

    /// Compares two snapshots of the same repository.
    public static func diff(
        previous: [String: String],
        current: [String: String],
        sections: [String: String] = [:]
    ) -> SourceChanges {
        var added: [PackageChange] = []
        var updated: [PackageChange] = []
        var removed: [PackageChange] = []

        for (name, version) in current {
            let section = sections[name]
            if let old = previous[name] {
                if old != version {
                    updated.append(PackageChange(name: name, section: section, fromVersion: old, toVersion: version))
                }
            } else {
                added.append(PackageChange(name: name, section: section, fromVersion: nil, toVersion: version))
            }
        }
        for (name, old) in previous where current[name] == nil {
            removed.append(PackageChange(name: name, section: sections[name], fromVersion: old, toVersion: nil))
        }

        let byName: (PackageChange, PackageChange) -> Bool = { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        return SourceChanges(
            added: added.sorted(by: byName),
            updated: updated.sorted(by: byName),
            removed: removed.sorted(by: byName)
        )
    }

    /// Flattens a refresh result into timestamped feed entries.
    public static func entries(for result: SourceRefreshResult, date: Date? = nil) -> [ChangeLogEntry] {
        let timestamp = date ?? result.refreshedAt
        let name = result.sourceName
        var entries: [ChangeLogEntry] = []
        for change in result.changes.added {
            entries.append(ChangeLogEntry(date: timestamp, sourceID: result.sourceID, sourceName: name, packageName: change.name, section: change.section, fromVersion: nil, toVersion: change.toVersion, kind: .added))
        }
        for change in result.changes.updated {
            entries.append(ChangeLogEntry(date: timestamp, sourceID: result.sourceID, sourceName: name, packageName: change.name, section: change.section, fromVersion: change.fromVersion, toVersion: change.toVersion, kind: .updated))
        }
        for change in result.changes.removed {
            entries.append(ChangeLogEntry(date: timestamp, sourceID: result.sourceID, sourceName: name, packageName: change.name, section: change.section, fromVersion: change.fromVersion, toVersion: nil, kind: .removed))
        }
        return entries
    }
}
