import SwiftUI

struct AddSourceView: View {
    @Environment(SydiaStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var errorMessage: String?
    @State private var isWorking = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextEditor(text: $text)
                        .font(.system(.footnote, design: .monospaced))
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .frame(minHeight: 140)
                        .overlay(alignment: .topLeading) {
                            if text.isEmpty {
                                Text("https://repo.example.com/")
                                    .font(.system(.footnote, design: .monospaced))
                                    .foregroundStyle(.tertiary)
                                    .padding(.top, 8)
                                    .padding(.leading, 5)
                                    .allowsHitTesting(false)
                            }
                        }
                } header: {
                    Text("Repository")
                } footer: {
                    Text("Paste a repository URL, an APT one-line entry such as deb https://repo.example/ ./, or a deb822 .sources stanza. Remote repositories must use HTTPS; plain HTTP is accepted only for localhost.")
                }

                if let errorMessage {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }

                Section {
                    Button {
                        Task { await add() }
                    } label: {
                        HStack(spacing: 8) {
                            if isWorking { ProgressView() }
                            Text(isWorking ? "Verifying Repository…" : "Add Repository")
                                .fontWeight(.semibold)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isWorking)
                }
            }
            .navigationTitle("Add Source")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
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
