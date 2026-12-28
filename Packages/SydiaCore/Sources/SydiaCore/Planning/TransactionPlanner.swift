import Foundation

/// Resolves a queue of user requests into an ordered, validated plan.
///
/// The planner is pure and synchronous: it never touches the network or disk,
/// which makes every dependency/conflict rule straightforward to unit test.
///
/// Rules implemented:
/// - Dependencies (`Depends`, `Pre-Depends`) are satisfied by installed
///   packages, by packages already in the plan, or by adding the best candidate
///   (real name or virtual `Provides`) from the catalog, recursively.
/// - `Conflicts` / `Breaks` against any package remaining in the final state
///   are reported as errors rather than silently removing user packages.
/// - Removing a package that another remaining package depends on is an error,
///   as is removing an `Essential` package.
/// - Virtual providers satisfy unversioned dependencies; versioned
///   dependencies require a versioned `Provides`.
public struct TransactionPlanner: Sendable {
    public let catalog: PackageCatalog

    public init(catalog: PackageCatalog) {
        self.catalog = catalog
    }

    public func plan(queue: [QueueItem], installed: InstalledPackages) -> TransactionPlan {
        var issues: [PlanIssue] = []
        var issueKeys = Set<String>()

        func addIssue(_ severity: PlanIssue.Severity, _ message: String) {
            let key = "\(severity.rawValue)|\(message)"
            if issueKeys.insert(key).inserted {
                issues.append(PlanIssue(severity: severity, message: message))
            }
        }

        // The package set as it will look once the plan has been applied.
        var finalState: [String: PackageRecord] = [:]
        for record in installed.records {
            finalState[record.name.lowercased()] = record
        }

        var explicitRemovals: [String: InstalledPackage] = [:]
        var operations: [String: PlannedOperation] = [:]
        var installOrder: [String] = []
        var orderedKeys = Set<String>()
        var installRequests: [(name: String, action: QueueAction)] = []

        // MARK: Phase 1 — explicit removals

        for item in queue {
            let key = item.name.lowercased()
            switch item.action {
            case .remove:
                guard operations[key] == nil, explicitRemovals[key] == nil else { continue }
                guard let existing = installed[key] else {
                    addIssue(.warning, "\(item.name) is not installed")
                    continue
                }
                if existing.record.isEssential {
                    addIssue(.error, "\(existing.record.title) is an essential package and cannot be removed")
                    continue
                }
                explicitRemovals[key] = existing
                finalState[key] = nil
                operations[key] = PlannedOperation(
                    action: .remove,
                    package: existing.record,
                    installedVersion: existing.record.version
                )
            case .install, .upgrade, .reinstall:
                installRequests.append((item.name, item.action))
            }
        }

        // MARK: Phase 2 — installs and dependency closure

        func recordOperation(for candidate: PackageRecord, explicitAction: QueueAction?) {
            let key = candidate.name.lowercased()

            if explicitRemovals[key] != nil {
                addIssue(.error, "\(candidate.title) is required as a dependency but was requested for removal")
                return
            }
            if let existingOperation = operations[key], !existingOperation.isRemoval {
                return // Already planned with the catalog's best candidate.
            }

            let existing = installed[key]
            let action: PlannedOperation.Action

            if let explicitAction {
                switch explicitAction {
                case .reinstall:
                    action = existing == nil ? .install : .reinstall
                case .upgrade:
                    if let existing {
                        guard candidate.version > existing.record.version else { return }
                        action = .upgrade
                    } else {
                        action = .install
                    }
                case .install:
                    if let existing {
                        if candidate.version == existing.record.version { return }
                        action = candidate.version > existing.record.version ? .upgrade : .downgrade
                    } else {
                        action = .install
                    }
                case .remove:
                    return
                }
            } else if let existing {
                if existing.record.version == candidate.version { return }
                action = candidate.version > existing.record.version ? .upgrade : .downgrade
            } else {
                action = .install
            }

            operations[key] = PlannedOperation(
                action: action,
                package: candidate,
                installedVersion: existing?.record.version
            )
            finalState[key] = candidate

            resolveDependencies(of: candidate)

            if orderedKeys.insert(key).inserted {
                installOrder.append(key)
            }
        }

        func resolveDependencies(of candidate: PackageRecord) {
            for dependency in candidate.requiredDependencies {
                if finalState.values.contains(where: { $0.satisfies(dependency) }) { continue }

                var provider: PackageRecord?
                for alternative in dependency.alternatives {
                    if let found = catalog.bestCandidate(matching: alternative) {
                        provider = found
                        break
                    }
                }
                guard let provider else {
                    addIssue(.error, "Unable to find a package that satisfies “\(dependency)” required by \(candidate.title)")
                    continue
                }
                guard provider.name.caseInsensitiveCompare(candidate.name) != .orderedSame else { continue }

                let providerKey = provider.name.lowercased()
                if explicitRemovals[providerKey] != nil {
                    addIssue(.error, "\(provider.title) is required by \(candidate.title) but was requested for removal")
                    continue
                }

                recordOperation(for: provider, explicitAction: nil)

                if !finalState.values.contains(where: { $0.satisfies(dependency) }) {
                    addIssue(.error, "Unable to satisfy “\(dependency)” required by \(candidate.title)")
                }
            }
        }

        for request in installRequests {
            guard let candidate = catalog.best(named: request.name) else {
                addIssue(.error, "Package “\(request.name)” was not found in any enabled source")
                continue
            }
            recordOperation(for: candidate, explicitAction: request.action)
        }

        // MARK: Phase 3 — conflicts and breaks

        let sortedOperations = operations.sorted { $0.key < $1.key }
        let finalRecords = finalState

        for (key, operation) in sortedOperations where !operation.isRemoval {
            let candidate = operation.package
            for constraint in candidate.conflicts + candidate.breaks {
                for (otherKey, other) in finalRecords where otherKey != key {
                    if other.satisfies(constraint) {
                        addIssue(.error, "\(candidate.title) conflicts with \(other.title)")
                    }
                }
            }
        }

        // Installed packages whose Conflicts/Breaks would be violated by a new arrival.
        for (newKey, operation) in sortedOperations where !operation.isRemoval {
            let candidate = operation.package
            for (otherKey, other) in finalRecords where otherKey != newKey {
                let otherIsNew = operations[otherKey].map { !$0.isRemoval } ?? false
                if otherIsNew { continue }
                for constraint in other.conflicts + other.breaks {
                    if candidate.satisfies(constraint) {
                        addIssue(.error, "\(candidate.title) conflicts with installed package \(other.title)")
                    }
                }
            }
        }

        // MARK: Phase 4 — removal safety

        for (_, removal) in sortedOperations where removal.isRemoval {
            let removed = removal.package
            for (_, other) in finalRecords {
                for dependency in other.requiredDependencies {
                    if finalRecords.values.contains(where: { $0.satisfies(dependency) }) { continue }
                    if removed.satisfies(dependency) {
                        addIssue(.error, "Cannot remove \(removed.title): \(other.title) depends on it")
                    }
                }
            }
        }

        // MARK: Phase 5 — ordering

        let removalOps = sortedOperations
            .filter { $0.value.isRemoval }
            .map(\.value)
            .sorted { $0.package.name.localizedCaseInsensitiveCompare($1.package.name) == .orderedAscending }

        var remainingRemovals = removalOps
        var orderedRemovals: [PlannedOperation] = []
        while !remainingRemovals.isEmpty {
            let readyIndex = remainingRemovals.firstIndex { candidate in
                !remainingRemovals.contains { other in
                    other.id != candidate.id
                        && other.package.requiredDependencies.contains { candidate.package.satisfies($0) }
                }
            }
            if let readyIndex {
                orderedRemovals.append(remainingRemovals.remove(at: readyIndex))
            } else {
                // Dependency cycle among removals: keep deterministic order.
                orderedRemovals.append(contentsOf: remainingRemovals)
                remainingRemovals.removeAll()
            }
        }

        let orderedInstalls = installOrder.compactMap { operations[$0] }
        let orderedOperations = orderedRemovals + orderedInstalls

        let downloadBytes = orderedOperations.reduce(0) { total, operation in
            operation.isRemoval ? total : total + (operation.package.downloadSize ?? 0)
        }

        return TransactionPlan(operations: orderedOperations, issues: issues, totalDownloadBytes: downloadBytes)
    }
}
