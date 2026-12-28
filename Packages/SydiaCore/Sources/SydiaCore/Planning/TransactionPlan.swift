import Foundation

/// A user-requested action waiting in the queue.
public enum QueueAction: String, Sendable, Hashable, Codable, CaseIterable {
    case install
    case remove
    case upgrade
    case reinstall
}

/// One queued request, unique per package name.
public struct QueueItem: Sendable, Hashable, Codable, Identifiable {
    public var name: String
    public var action: QueueAction

    public var id: String { name.lowercased() }

    public init(name: String, action: QueueAction) {
        self.name = name
        self.action = action
    }
}

/// One concrete operation in an executable transaction plan.
public struct PlannedOperation: Sendable, Hashable, Codable, Identifiable {
    public enum Action: String, Sendable, Hashable, Codable {
        case install
        case upgrade
        case downgrade
        case reinstall
        case remove

        public var isRemoval: Bool { self == .remove }
    }

    public let action: Action
    /// For removals this is the currently installed record.
    public let package: PackageRecord
    public let installedVersion: DebianVersion?

    public var id: String { "\(action.rawValue):\(package.name.lowercased()):\(package.architecture)" }
    public var isRemoval: Bool { action.isRemoval }

    public init(action: Action, package: PackageRecord, installedVersion: DebianVersion? = nil) {
        self.action = action
        self.package = package
        self.installedVersion = installedVersion
    }
}

/// A problem discovered while planning a transaction.
public struct PlanIssue: Sendable, Hashable, Codable, Identifiable {
    public enum Severity: String, Sendable, Hashable, Codable {
        case error
        case warning
    }

    public let severity: Severity
    public let message: String

    public var id: String { "\(severity.rawValue)|\(message)" }

    public init(severity: Severity, message: String) {
        self.severity = severity
        self.message = message
    }
}

/// The result of resolving a queue against the catalog and installed set.
///
/// `operations` is in execution order: removals (dependents first), then
/// installs/upgrades/reinstalls (dependencies first). The plan is executable
/// only when it has at least one operation and no error-level issues.
public struct TransactionPlan: Sendable, Hashable, Codable {
    public let operations: [PlannedOperation]
    public let issues: [PlanIssue]
    public let totalDownloadBytes: Int

    public init(operations: [PlannedOperation], issues: [PlanIssue], totalDownloadBytes: Int) {
        self.operations = operations
        self.issues = issues
        self.totalDownloadBytes = totalDownloadBytes
    }

    public static let empty = TransactionPlan(operations: [], issues: [], totalDownloadBytes: 0)

    public var errors: [PlanIssue] { issues.filter { $0.severity == .error } }
    public var warnings: [PlanIssue] { issues.filter { $0.severity == .warning } }
    public var isEmpty: Bool { operations.isEmpty }
    public var isExecutable: Bool { !operations.isEmpty && errors.isEmpty }

    public var removals: [PlannedOperation] { operations.filter(\.isRemoval) }
    public var installations: [PlannedOperation] { operations.filter { !$0.isRemoval } }
}
