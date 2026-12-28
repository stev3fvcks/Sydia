import SwiftUI
import Stev3UI
import SydiaCore

struct QueueView: View {
    @Environment(SydiaStore.self) private var store

    private var subtitle: String {
        if store.execution.isRunning { return "Applying transaction" }
        if store.queue.isEmpty { return "Nothing queued" }
        let operations = store.plan.operations.count
        let bytes = formattedByteCount(store.plan.totalDownloadBytes)
        return "\(operations) \(operations == 1 ? "operation" : "operations") · \(bytes) download"
    }

    var body: some View {
        SydiaScreen {
            SydiaRootHeader(title: "Queue", subtitle: subtitle) {
                if !store.queue.isEmpty, !store.execution.isRunning {
                    HeaderTextButton(title: "Clear", tint: Palette.steel, isDestructive: true) {
                        Haptic.tap()
                        store.clearQueue()
                    }
                }
            }

            if store.execution.isRunning {
                runningView
            } else if store.queue.isEmpty {
                Stev3EmptyState(
                    systemImage: "arrow.down.circle",
                    title: "Queue is Empty",
                    message: "Add packages from Search, Sources or Installed. Sydia resolves dependencies and conflicts into an ordered plan before anything is applied."
                )
                .padding(.top, 6)
            } else {
                queueContent
            }
        }
        .safeAreaInset(edge: .bottom) {
            if !store.queue.isEmpty, !store.execution.isRunning {
                confirmBar
            }
        }
        .toolbar(.hidden, for: .navigationBar)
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

    // MARK: - Plan

    @ViewBuilder
    private var queueContent: some View {
        statsRow

        if !store.plan.removals.isEmpty {
            SectionHeading("Remove", trailing: "\(store.plan.removals.count)")
            VStack(spacing: 10) {
                ForEach(store.plan.removals) { operation in
                    OperationCard(operation: operation)
                }
            }
        }

        if !store.plan.installations.isEmpty {
            SectionHeading("Install & Update", trailing: "\(store.plan.installations.count)")
            VStack(spacing: 10) {
                ForEach(store.plan.installations) { operation in
                    OperationCard(operation: operation)
                }
            }
        }

        if store.plan.operations.isEmpty, store.plan.errors.isEmpty {
            HStack(alignment: .top, spacing: 9) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Palette.success)
                Text("Nothing to do. Every queued package is already installed at the requested version, or no longer needs changes. Remove the entries or pick a different action.")
                    .font(.system(size: 12.5, weight: .medium, design: .rounded))
                    .foregroundStyle(Palette.steel)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(13)
            .frame(maxWidth: .infinity, alignment: .leading)
            .stev3Panel(cornerRadius: 15)
        }

        if !store.plan.issues.isEmpty {
            SectionHeading("Issues", trailing: "\(store.plan.issues.count)")
            VStack(spacing: 8) {
                ForEach(store.plan.issues) { issue in
                    HStack(alignment: .top, spacing: 9) {
                        Image(systemName: issue.severity == .error ? "xmark.octagon.fill" : "exclamationmark.triangle.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(issue.severity == .error ? Palette.danger : Palette.warning)
                            .padding(.top, 1)
                        Text(issue.message)
                            .font(.system(size: 12.5, weight: .medium, design: .rounded))
                            .foregroundStyle(issue.severity == .error ? Palette.danger : Palette.warning)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .stev3Panel(
                        cornerRadius: 14,
                        fill: (issue.severity == .error ? Palette.danger : Palette.warning).opacity(0.09)
                    )
                }
            }
        }

        if store.plan.isExecutable {
            SectionHeading("Summary")
            SydiaInfoPanel {
                if store.plan.totalDownloadBytes > 0 {
                    Stev3LabeledRow("Estimated Download", value: formattedByteCount(store.plan.totalDownloadBytes))
                } else {
                    Stev3LabeledRow("Estimated Download", value: "Unknown")
                }
                ForEach(store.plan.operations.filter { !$0.isRemoval }) { operation in
                    if let size = operation.package.compactSize {
                        PanelDivider()
                        Stev3LabeledRow(operation.package.title, value: size)
                    }
                }
            }
            Text(store.installerIsSimulated
                ? "Simulation backend: confirming records these operations in Sydia's own registry without modifying iOS system files."
                : "Confirming runs \(store.installerName) for each operation in order.")
                .font(.system(size: 12, weight: .regular, design: .rounded))
                .foregroundStyle(Palette.smoke)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
        }
    }

    private var statsRow: some View {
        HStack(spacing: 10) {
            StatTile(label: "Install", value: "\(store.plan.installations.count)", accent: SydiaBrand.accent)
            StatTile(label: "Remove", value: "\(store.plan.removals.count)", accent: Palette.danger)
            StatTile(label: "Download", value: formattedByteCount(store.plan.totalDownloadBytes), accent: Palette.white)
        }
    }

    // MARK: - Confirm bar

    private var confirmBar: some View {
        VStack(spacing: 8) {
            if !store.plan.errors.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                    Text("Resolve the issues above before confirming.")
                    Spacer(minLength: 0)
                }
                .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                .foregroundStyle(Palette.danger)
            }
            Button {
                Haptic.tap()
                Task { await store.confirmQueue() }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: store.plan.isExecutable ? "checkmark.seal.fill" : "lock.fill")
                        .font(.system(size: 13, weight: .bold))
                    Text(confirmTitle)
                }
            }
            .buttonStyle(Stev3PrimaryButtonStyle(height: 52))
            .disabled(!store.plan.isExecutable)
            .opacity(store.plan.isExecutable ? 1 : 0.55)
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(
            Palette.ink.opacity(0.94)
                .overlay(alignment: .top) { Stev3Divider() }
                .ignoresSafeArea(edges: .bottom)
        )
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
        VStack(spacing: 18) {
            Stev3ProgressRing(
                progress: store.execution.totalCount > 0
                    ? Double(store.execution.completedCount) / Double(store.execution.totalCount)
                    : nil,
                size: 132,
                lineWidth: 10
            )
            .padding(.top, 24)

            VStack(spacing: 6) {
                Text(store.execution.message)
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                    .foregroundStyle(Palette.white)
                    .multilineTextAlignment(.center)
                Text("\(store.execution.completedCount) OF \(store.execution.totalCount) OPERATIONS")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .tracking(1.2)
                    .foregroundStyle(Palette.steel)
            }

            Stev3SegmentedBar(segments: (0..<max(store.execution.totalCount, 1)).map { index in
                Stev3SegmentedBar.Segment(
                    color: index < store.execution.completedCount ? Palette.white : Palette.graphite,
                    outlined: false
                )
            })

            Text(store.installerIsSimulated
                ? "Simulation backend — Sydia's package registry is updated; no system files are touched."
                : "Backend: \(store.installerName)")
                .font(.system(size: 12, weight: .regular, design: .rounded))
                .foregroundStyle(Palette.smoke)
                .multilineTextAlignment(.center)
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .stev3Panel(cornerRadius: 22)
    }
}

private struct StatTile: View {
    let label: String
    let value: String
    let accent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label.uppercased())
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .tracking(1.2)
                .foregroundStyle(Palette.steel)
            Text(value)
                .font(.system(size: 18, weight: .heavy, design: .rounded))
                .foregroundStyle(accent)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .stev3Panel(cornerRadius: 15)
    }
}

struct OperationCard: View {
    @Environment(SydiaStore.self) private var store
    let operation: PlannedOperation

    var body: some View {
        HStack(alignment: .center, spacing: 11) {
            PackageIcon(record: operation.package, size: 40)
            VStack(alignment: .leading, spacing: 3) {
                Text(operation.package.title)
                    .font(.system(size: 14.5, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.white)
                    .lineLimit(1)
                Text(detailLine)
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(Palette.steel)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 4) {
                Stev3Tag(actionTitle, color: actionColor)
                if !operation.isRemoval, let size = operation.package.compactSize {
                    Text(size)
                        .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(Palette.smoke)
                }
            }
            Stev3IconButton(systemImage: "xmark", accessibilityLabel: "Remove \(operation.package.title) from queue", size: 28) {
                store.removeQueueItem(id: operation.package.name.lowercased())
            }
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .stev3Panel(cornerRadius: 15)
    }

    private var detailLine: String {
        switch operation.action {
        case .install:
            return "Install \(operation.package.versionString)"
        case .upgrade, .downgrade:
            return "\(operation.installedVersion?.description ?? "?") → \(operation.package.versionString)"
        case .reinstall:
            return "Reinstall \(operation.package.versionString)"
        case .remove:
            return "Remove \(operation.installedVersion?.description ?? operation.package.versionString)"
        }
    }

    private var actionTitle: String {
        switch operation.action {
        case .install: return "Install"
        case .upgrade: return "Upgrade"
        case .downgrade: return "Downgrade"
        case .reinstall: return "Reinstall"
        case .remove: return "Remove"
        }
    }

    private var actionColor: Color {
        switch operation.action {
        case .install, .upgrade, .reinstall: return SydiaBrand.accent
        case .downgrade: return Palette.warning
        case .remove: return Palette.danger
        }
    }
}
