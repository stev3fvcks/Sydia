import SwiftUI
import Stev3UI
import SydiaCore

/// Confirmation sheet shown when Sydia receives a `sydia://source?...` deep
/// link. External links can only *propose* a repository: the user reviews it
/// here and nothing is added or refreshed until they tap Add Repository.
struct AddSourceConfirmView: View {
    @Environment(SydiaStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let source: RepositorySource
    @State private var isWorking = false
    @State private var message: String?

    var body: some View {
        NavigationStack {
            ZStack {
                Stev3Background()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 12) {
                                SourceAvatar(source: source, size: 48)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Add this repository?")
                                        .font(.system(size: 20, weight: .heavy, design: .rounded))
                                        .foregroundStyle(Palette.white)
                                    Text("Requested by a sydia:// link")
                                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                        .tracking(0.6)
                                        .foregroundStyle(Palette.steel)
                                }
                                Spacer(minLength: 0)
                            }
                            Text(source.uri)
                                .font(.system(size: 12, weight: .medium, design: .monospaced))
                                .foregroundStyle(Palette.white)
                                .lineLimit(2)
                                .textSelection(.enabled)
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .stev3Panel(cornerRadius: 18)

                        SectionHeading("Repository")
                        SydiaInfoPanel {
                            Stev3LabeledRow("Host", value: source.host)
                            PanelDivider()
                            Stev3LabeledRow("Format", value: source.isFlat ? "Flat (./)" : "Dists")
                            PanelDivider()
                            Stev3LabeledRow("Suite", value: source.isFlat ? "./" : source.suite, monospaced: true)
                            PanelDivider()
                            Stev3LabeledRow(
                                "Components",
                                value: source.components.isEmpty ? "—" : source.components.joined(separator: ", "),
                                monospaced: true
                            )
                            if let label = source.label {
                                PanelDivider()
                                Stev3LabeledRow("Label", value: label)
                            }
                        }

                        HStack(alignment: .top, spacing: 9) {
                            Image(systemName: "lock.shield.fill")
                                .foregroundStyle(Palette.success)
                            Text("Only HTTPS repositories are accepted. Sydia will fetch the repository's Release file and verify each index against its checksum after you confirm.")
                                .font(.system(size: 12.5, weight: .regular, design: .rounded))
                                .foregroundStyle(Palette.steel)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.horizontal, 4)

                        if let message {
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundStyle(Palette.warning)
                                Text(message)
                                    .font(.system(size: 12.5, weight: .medium, design: .rounded))
                                    .foregroundStyle(Palette.warning)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .stev3Panel(cornerRadius: 14, fill: Palette.warning.opacity(0.09))
                        }

                        Button {
                            Task { await confirm() }
                        } label: {
                            HStack(spacing: 8) {
                                if isWorking { ProgressView().tint(.white) }
                                Text(isWorking ? "Adding & Refreshing…" : "Add Repository")
                            }
                        }
                        .buttonStyle(Stev3PrimaryButtonStyle())
                        .disabled(isWorking)
                    }
                    .padding(16)
                }
            }
            .navigationTitle("Confirm Source")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Palette.ink, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        store.cancelPendingSourceAddition()
                        dismiss()
                    }
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(SydiaBrand.accent)
                }
            }
        }
        .preferredColorScheme(.dark)
        .interactiveDismissDisabled(isWorking)
    }

    private func confirm() async {
        Haptic.tap()
        isWorking = true
        message = nil
        let added = await store.confirmPendingSourceAddition()
        isWorking = false
        if added {
            Haptic.pass()
            dismiss()
        } else {
            Haptic.fail()
            message = "This repository is already in your source list, so nothing was added."
        }
    }
}
