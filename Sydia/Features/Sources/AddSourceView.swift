import SwiftUI
import Stev3UI

struct AddSourceView: View {
    @Environment(SydiaStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var errorMessage: String?
    @State private var isWorking = false

    var body: some View {
        NavigationStack {
            ZStack {
                Stev3Background()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        Text("Paste a repository URL, an APT one-line entry such as deb https://repo.example/ ./, or a deb822 .sources stanza. Remote repositories must use HTTPS; plain HTTP is accepted only for localhost.")
                            .font(.system(size: 13, weight: .regular, design: .rounded))
                            .foregroundStyle(Palette.steel)
                            .fixedSize(horizontal: false, vertical: true)

                        SectionHeading("Repository")

                        ZStack(alignment: .topLeading) {
                            if text.isEmpty {
                                Text("https://repo.example.com/")
                                    .font(.system(size: 12.5, weight: .regular, design: .monospaced))
                                    .foregroundStyle(Palette.smoke)
                                    .padding(.top, 10)
                                    .padding(.leading, 6)
                                    .allowsHitTesting(false)
                            }
                            TextEditor(text: $text)
                                .font(.system(size: 12.5, weight: .regular, design: .monospaced))
                                .foregroundStyle(Palette.white)
                                .tint(SydiaBrand.accent)
                                .scrollContentBackground(.hidden)
                                .autocorrectionDisabled()
                                .textInputAutocapitalization(.never)
                                .frame(minHeight: 160)
                                .padding(.horizontal, 2)
                                .padding(.vertical, 4)
                        }
                        .padding(8)
                        .stev3Well(cornerRadius: 14)

                        if let errorMessage {
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundStyle(Palette.danger)
                                Text(errorMessage)
                                    .font(.system(size: 12.5, weight: .medium, design: .rounded))
                                    .foregroundStyle(Palette.danger)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .stev3Panel(cornerRadius: 14, fill: Palette.danger.opacity(0.10))
                        }

                        Button {
                            Task { await add() }
                        } label: {
                            HStack(spacing: 8) {
                                if isWorking {
                                    ProgressView().tint(.white)
                                }
                                Text(isWorking ? "Verifying Repository…" : "Add Repository")
                            }
                        }
                        .buttonStyle(Stev3PrimaryButtonStyle())
                        .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isWorking)
                        .opacity(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.5 : 1)
                    }
                    .padding(16)
                }
            }
            .navigationTitle("Add Source")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Palette.ink, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(SydiaBrand.accent)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func add() async {
        isWorking = true
        errorMessage = nil
        let added = await store.addSources(from: text)
        isWorking = false
        if added.isEmpty {
            errorMessage = "That is not a valid HTTPS repository URL or APT source entry, or it is already in your list."
        } else {
            dismiss()
        }
    }
}
