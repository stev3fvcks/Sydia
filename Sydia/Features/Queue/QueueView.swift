import SwiftUI
import SydiaCore

struct QueueView: View {
    @Environment(SydiaStore.self) private var store

    var body: some View {
        Group {
            if store.execution.isRunning {
                runningView
            } else if store.queue.isEmpty {
                ContentUnavailableView(
                    "Queue is Empty",
                    systemImage: "arrow.down.circle",
                    description: Text("Add packages from Search, Sources or Installed. Sydia resolves dependencies and conflicts before anything is applied.")
                )
            } else {
                queueList
            }
        }
        .navigationTitle("Queue")
        .toolbar {
            if !store.queue.isEmpty, !store.execution.isRunning {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Clear", role: .destructive) {
                        store.clearQueue()
                    }
                }
            }
        }
        .alert("Transaction Failed", isPresented: errorBinding) {
            Button("OK", role: .cancel) { store.dismissExecutionMessage() }
        } message: {
            Text(store.execution.errorMessage ?? "")
        }
        .alert("Complete", isPresented: completionBinding) {
            Button("OK") { store.dismissExecutionMessage() }
        } message: {
            Text(store.execution.completionMessage ?? "")
        }
    }

    private var errorBinding: Binding<Bool> {
        Binding(
            get: { store.execution.errorMessage != nil },
            set: { if !$0 { store.dismissExecutionMessage() } }
        )
    }

    private var completionBinding: Binding<Bool> {
        Binding(
            get: { store.execution.completionMessage != nil },
            set: { if !$0 { store.dismissExecutionMessage() } }
        )
    }

    // MARK: - Queue list

    private var queueList: some View {
        List {
            if !store.plan.removals.isEmpty {
                Section("Remove") {
                    ForEach(store.plan.removals) { operation in
                        OperationRow(operation: operation)
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    store.removeQueueItem(id: operation.package.name.lowercased())
                                } label: {
                                    Label("Unqueue", systemImage: "minus.circle")
                                }
                            }
                    }
                }
            }

            if !store.plan.installations.isEmpty {
                Section("Install & Update") {
                    ForEach(store.plan.installations) { operation in
                        OperationRow(operation: operation)
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    store.removeQueueItem(id: operation.package.name.lowercased())
                                } label: {
                                    Label("Unqueue", systemImage: "minus.circle")
                                }
                            }
                    }
                }
            }

            if store.plan.operations.isEmpty, store.plan.errors.isEmpty {
                Section {
                    Label("Nothing to do. Every queued package is already installed at the requested version, or no longer needs changes. Remove the entries or pick a different action.", systemImage: "checkmark.circle")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            if !store.plan.issues.isEmpty {
                Section("Issues") {
                    ForEach(store.plan.issues) { issue in
                        Label(issue.message, systemImage: issue.severity == .error ? "xmark.octagon.fill" : "exclamationmark.triangle.fill")
                            .font(.footnote)
                            .foregroundStyle(issue.severity == .error ? .red : .orange)
                    }
                }
            }

            if store.plan.isExecutable {
                Section {
                    if store.plan.totalDownloadBytes > 0 {
                        LabeledContent("Estimated Download", value: formattedByteCount(store.plan.totalDownloadBytes))
                    }
                    ForEach(store.plan.operations.filter { !$0.isRemoval }) { operation in
                        if let size = operation.package.compactSize {
                            LabeledContent(operation.package.title, value: size)
                                .font(.footnote)
                        }
                    }
                } header: {
                    Text("Summary")
                } footer: {
                    Text(store.installerIsSimulated
                        ? "Simulation backend: confirming records these operations in Sydia's own registry without modifying iOS system files."
                        : "Confirming runs \(store.installerName) for each operation in order.")
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            confirmBar
        }
    }

    private var confirmBar: some View {
        VStack(spacing: 8) {
            if !store.plan.errors.isEmpty {
                Label("Resolve the issues above before confirming.", systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.red)
            }
            Button {
                Task { await store.confirmQueue() }
            } label: {
                Text(confirmTitle)
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(!store.plan.isExecutable)
        }
        .padding(.horizontal)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(.bar)
    }

    private var confirmTitle: String {
        guard store.plan.isExecutable else { return "Cannot Confirm" }
        let installCount = store.plan.installations.count
        let removeCount = store.plan.removals.count
        var parts: [String] = []
        if installCount > 0 { parts.append("Install \(installCount)") }
        if removeCount > 0 { parts.append("Remove \(removeCount)") }
        return "Confirm — \(parts.joined(separator: ", "))"
    }

    // MARK: - Running

    private var runningView: some View {
        VStack(spacing: 16) {
            Spacer()
            ProgressView()
                .controlSize(.large)
            Text(store.execution.message)
                .font(.headline)
                .multilineTextAlignment(.center)
            if store.execution.totalCount > 0 {
                ProgressView(
                    value: Double(store.execution.completedCount),
                    total: Double(store.execution.totalCount)
                )
                .frame(maxWidth: 260)
                Text("\(store.execution.completedCount) of \(store.execution.totalCount) operations")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Text(store.installerIsSimulated
                ? "Simulation backend — Sydia's package registry is updated; no system files are touched."
                : "Backend: \(store.installerName)")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct OperationRow: View {
    let operation: PlannedOperation

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            PackageIcon(record: operation.package, size: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(operation.package.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Text(detailLine)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 2) {
                Text(actionTitle)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(actionColor)
                if !operation.isRemoval, let size = operation.package.compactSize {
                    Text(size)
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .padding(.vertical, 2)
    }

    private var detailLine: String {
        switch operation.action {
        case .install:
            return "Install \(operation.package.versionString)"
        case .upgrade:
            return "\(operation.installedVersion?.description ?? "?") → \(operation.package.versionString)"
        case .downgrade:
            return "\(operation.installedVersion?.description ?? "?") → \(operation.package.versionString)"
        case .reinstall:
            return "Reinstall \(operation.package.versionString)"
        case .remove:
            return "Remove \(operation.installedVersion?.description ?? operation.package.versionString)"
        }
    }

    private var actionTitle: String {
        switch operation.action {
        case .install: return "INSTALL"
        case .upgrade: return "UPGRADE"
        case .downgrade: return "DOWNGRADE"
        case .reinstall: return "REINSTALL"
        case .remove: return "REMOVE"
        }
    }

    private var actionColor: Color {
        switch operation.action {
        case .install, .upgrade, .reinstall: return .accentColor
        case .downgrade: return .orange
        case .remove: return .red
        }
    }
}
