import Foundation

/// A package installed on the device, together with the metadata it was
/// installed from and when it happened.
public struct InstalledPackage: Sendable, Hashable, Codable, Identifiable {
    public var record: PackageRecord
    public var installedAt: Date

    public var id: String { record.name.lowercased() }

    public init(record: PackageRecord, installedAt: Date = Date()) {
        self.record = record
        self.installedAt = installedAt
    }
}

/// The set of installed packages, keyed by lowercased package name.
public struct InstalledPackages: Sendable, Hashable, Codable {
    private var byName: [String: InstalledPackage]

    public init(_ packages: [InstalledPackage] = []) {
        self.byName = [:]
        for package in packages {
            self.byName[package.record.name.lowercased()] = package
        }
    }

    public var isEmpty: Bool { byName.isEmpty }
    public var count: Int { byName.count }

    /// Installed packages sorted by display title.
    public var all: [InstalledPackage] {
        byName.values.sorted {
            $0.record.title.localizedCaseInsensitiveCompare($1.record.title) == .orderedAscending
        }
    }

    public var records: [PackageRecord] {
        byName.values.map(\.record)
    }

    public subscript(name: String) -> InstalledPackage? {
        byName[name.lowercased()]
    }

    public func contains(_ name: String) -> Bool {
        byName[name.lowercased()] != nil
    }

    public mutating func install(_ record: PackageRecord, at date: Date = Date()) {
        byName[record.name.lowercased()] = InstalledPackage(record: record, installedAt: date)
    }

    public mutating func remove(name: String) {
        byName.removeValue(forKey: name.lowercased())
    }

    /// Installed packages that satisfy a dependency.
    public func satisfying(_ dependency: Dependency) -> [PackageRecord] {
        records.filter { $0.satisfies(dependency) }
    }

    public func satisfies(_ dependency: Dependency) -> Bool {
        records.contains { $0.satisfies(dependency) }
    }
}
