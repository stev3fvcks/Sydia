import SwiftUI
import Stev3UI
import SydiaCore

struct SettingsView: View {
    @Environment(SydiaStore.self) private var store
    @Environment(CommerceModel.self) private var commerce
    @Environment(PushModel.self) private var push
    @Environment(\.dismiss) private var dismiss
    @State private var showResetConfirmation = false
    @State private var showingStoreAccount = false
    @State private var updatingPush = false

    var body: some View {
        NavigationStack {
            ZStack {
                Stev3Background()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        SectionHeading("Repositories")
                        SydiaInfoPanel {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Refresh on Launch")
                                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                                        .foregroundStyle(Palette.white)
                                    Text("Check enabled sources when Sydia opens")
                                        .font(.system(size: 11.5, weight: .regular, design: .rounded))
                                        .foregroundStyle(Palette.steel)
                                }
                                Spacer(minLength: 8)
                                Toggle("", isOn: Binding(
                                    get: { store.refreshOnLaunch },
                                    set: { store.setRefreshOnLaunch($0) }
                                ))
                                .labelsHidden()
                                .tint(SydiaBrand.accent)
                            }
                            PanelDivider()
                            Button {
                                showResetConfirmation = true
                            } label: {
                                HStack(spacing: 9) {
                                    Image(systemName: "arrow.counterclockwise")
                                        .font(.system(size: 13, weight: .semibold))
                                    Text("Reset Default Sources")
                                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                                    Spacer(minLength: 0)
                                }
                                .foregroundStyle(Palette.danger)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                        Text("Default sources: Sydia (repo.sydia.dev), Chariz, Havoc, ElleKit and Procursus. Reset restores them and drops custom sources; installed packages and the changes history are kept.")
                            .font(.system(size: 12, weight: .regular, design: .rounded))
                            .foregroundStyle(Palette.smoke)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 4)

                        SectionHeading("Store")
                        SydiaInfoPanel {
                            Stev3LabeledRow("Store Accounts", value: "\(commerce.activeStorefronts.filter { commerce.account(forStore: $0.id) != nil }.count)")
                            PanelDivider()
                            Stev3LabeledRow("Owned Packages", value: "\(commerce.activeStorefronts.reduce(0) { $0 + commerce.ownedCount(forStore: $1.id) })")
                            PanelDivider()
                            Button {
                                showingStoreAccount = true
                            } label: {
                                HStack(spacing: 9) {
                                    Image(systemName: "person.crop.circle")
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(SydiaBrand.accent)
                                        .frame(width: 18)
                                    Text("Manage Store Account & Recovery Key")
                                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                                        .foregroundStyle(Palette.white)
                                    Spacer(minLength: 0)
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(Palette.smoke)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                        Text("Paid packages use an anonymous account per store. The account token, device token and recovery key are stored in the Keychain; the recovery key is the only way to restore purchases on a new device.")
                            .font(.system(size: 12, weight: .regular, design: .rounded))
                            .foregroundStyle(Palette.smoke)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 4)

                        SectionHeading("Notifications")
                        SydiaInfoPanel {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Welcome & Announcements")
                                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                                        .foregroundStyle(Palette.white)
                                    Text("Topic \(PushModel.defaultTopics.joined(separator: ", "))")
                                        .font(.system(size: 11.5, weight: .regular, design: .rounded))
                                        .foregroundStyle(Palette.steel)
                                }
                                Spacer(minLength: 8)
                                if updatingPush {
                                    ProgressView().controlSize(.small).tint(SydiaBrand.accent)
                                }
                                Toggle("", isOn: Binding(
                                    get: { push.enabled },
                                    set: { value in
                                        updatingPush = true
                                        Task {
                                            await push.setEnabled(value)
                                            updatingPush = false
                                        }
                                    }
                                ))
                                .labelsHidden()
                                .tint(SydiaBrand.accent)
                                .disabled(updatingPush)
                            }
                            PanelDivider()
                            HStack(spacing: 8) {
                                Image(systemName: push.lastError == nil ? "dot.radiowaves.left.and.right" : "exclamationmark.triangle.fill")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(push.lastError == nil ? SydiaBrand.accent : Palette.warning)
                                Text(push.lastError ?? push.statusMessage)
                                    .font(.system(size: 12.5, weight: .medium, design: .rounded))
                                    .foregroundStyle(push.lastError == nil ? Palette.steel : Palette.warning)
                                    .fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: 0)
                            }
                        }
                        Text("Delivered by Sydia's own push service at repo.sydia.dev using an HTTPS long-poll — no APNs and no Apple developer account. While Sydia is open, new notifications appear as local notifications; packages can use sydia-sdk to subscribe their own topics.")
                            .font(.system(size: 12, weight: .regular, design: .rounded))
                            .foregroundStyle(Palette.smoke)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 4)

                        SectionHeading("Installation")
                        SydiaInfoPanel {
                            Stev3LabeledRow("Backend", value: store.installerName)
                            PanelDivider()
                            Stev3LabeledRow("Mode", value: store.installerIsSimulated ? "Simulation" : "System (dpkg)")
                            PanelDivider()
                            Text(backendExplanation)
                                .font(.system(size: 12.5, weight: .regular, design: .rounded))
                                .foregroundStyle(Palette.steel)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        SectionHeading("Storage")
                        SydiaInfoPanel {
                            Stev3LabeledRow("Sources", value: "\(store.sources.count)")
                            PanelDivider()
                            Stev3LabeledRow("Known Packages", value: "\(store.catalog.uniquePackageCount)")
                            PanelDivider()
                            Stev3LabeledRow("Installed", value: "\(store.installed.count)")
                            PanelDivider()
                            Stev3LabeledRow("Index Cache", value: formattedByteCount(store.cacheBytes))
                            PanelDivider()
                            Stev3LabeledRow("Change Entries", value: "\(store.changeLog.count)")
                        }

                        SectionHeading("About")
                        SydiaInfoPanel {
                            Stev3LabeledRow("Version", value: appVersionString(), monospaced: true)
                            PanelDivider()
                            linkRow("Sydia on GitHub", systemImage: "chevron.left.forwardslash.chevron.right", url: "https://github.com/stev3fvcks/Sydia")
                            PanelDivider()
                            linkRow("sydia.dev", systemImage: "globe", url: "https://sydia.dev")
                            PanelDivider()
                            linkRow("Package template", systemImage: "shippingbox", url: "https://github.com/stev3fvcks/sydia-package-template")
                            PanelDivider()
                            linkRow("sydia-server", systemImage: "server.rack", url: "https://github.com/stev3fvcks/sydia-server")
                            PanelDivider()
                            linkRow("sydia-sdk", systemImage: "shippingbox.and.arrow.backward", url: "https://github.com/stev3fvcks/sydia-sdk")
                        }
                        Text("Sydia is free software, licensed under the GNU GPL v3 or later. Making the jailbreak community ready for AI and modern open-source software development.")
                            .font(.system(size: 12, weight: .regular, design: .rounded))
                            .foregroundStyle(Palette.smoke)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 4)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 32)
                    .frame(maxWidth: 720)
                    .frame(maxWidth: .infinity)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Palette.ink, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(SydiaBrand.accent)
                }
            }
            .sheet(isPresented: $showingStoreAccount) {
                StoreAccountView()
            }
            .alert("Reset Default Sources?", isPresented: $showResetConfirmation) {
                Button("Reset", role: .destructive) {
                    Task { await store.resetDefaultSources() }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This replaces your source list with the built-in repositories. Installed packages and the changes history are kept.")
            }
        }
        .preferredColorScheme(.dark)
    }

    private func linkRow(_ title: String, systemImage: String, url: String) -> some View {
        Link(destination: URL(string: url)!) {
            HStack(spacing: 9) {
                Image(systemName: systemImage)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(SydiaBrand.accent)
                    .frame(width: 18)
                Text(title)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.white)
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Palette.smoke)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var backendExplanation: String {
        if store.installerIsSimulated {
            return "No dpkg binary was found on this device (expected on stock iOS and the Simulator), so Sydia uses its simulation backend. Installing, upgrading and removing packages updates Sydia's own installed registry only; no system files are modified."
        }
        return "A dpkg binary was found on this device. Sydia downloads and verifies each .deb checksum and runs dpkg for every planned operation. This backend is experimental and requires a jailbroken device where dpkg is reachable by the app."
    }
}
