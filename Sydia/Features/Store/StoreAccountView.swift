import SwiftUI
import Stev3UI
import UIKit

/// Store account sheet: anonymous account details, recovery key, bound devices
/// and account recovery with a recovery key.
struct StoreAccountView: View {
    @Environment(CommerceModel.self) private var commerce
    @Environment(\.dismiss) private var dismiss

    @State private var revealedKeys: Set<String> = []
    @State private var recoveryInput = ""
    @State private var busyStore: String?
    @State private var message: String?
    @State private var errorMessage: String?

    private var storefronts: [StorefrontSource] {
        commerce.activeStorefronts
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Stev3Background()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        if let errorMessage {
                            notice(errorMessage, color: Palette.danger, symbol: "exclamationmark.triangle.fill")
                        }
                        if let message {
                            notice(message, color: Palette.success, symbol: "checkmark.seal.fill")
                        }
                        if storefronts.isEmpty {
                            Stev3EmptyState(
                                systemImage: "person.crop.circle",
                                title: "No Store Accounts",
                                message: "Store accounts are created automatically when you buy a paid package from a Sydia-enabled repository."
                            )
                        } else {
                            ForEach(storefronts) { storefront in
                                storeSection(storefront)
                                recoverySection(storefront)
                            }
                        }
                        Text("Accounts are anonymous: the server stores only SHA-256 digests of the account token, device token and recovery key. This device keeps them in the Keychain. A recovery key is single-use and rotates the account token, so keep a copy somewhere safe.")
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
            .navigationTitle("Store Account")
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
            .task {
                for storefront in storefronts {
                    await commerce.refreshDevices(forStore: storefront.id)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - Sections

    @ViewBuilder
    private func storeSection(_ storefront: StorefrontSource) -> some View {
        let storeKey = storefront.id
        let account = commerce.account(forStore: storeKey)
        VStack(alignment: .leading, spacing: 10) {
            SectionHeading(storefront.name, trailing: account == nil ? nil : "Signed in")
            SydiaInfoPanel {
                if let account {
                    Stev3LabeledRow("Store", value: storefront.baseURL.host ?? storeKey, monospaced: true)
                    PanelDivider()
                    Stev3LabeledRow("Account", value: account.accountID.isEmpty ? "—" : account.accountID, monospaced: true)
                    PanelDivider()
                    Stev3LabeledRow("Purchases", value: "\(commerce.ownedCount(forStore: storeKey))")
                    PanelDivider()
                    recoveryKeyRow(storeKey: storeKey, account: account)
                    PanelDivider()
                    HStack(spacing: 10) {
                        Stev3SmallButton(title: "Restore Purchases", systemImage: "arrow.clockwise") {
                            Task { await restorePurchases(storeKey: storeKey) }
                        }
                        if let key = account.recoveryKey, !key.isEmpty {
                            Stev3SmallButton(title: copiedKey(storeKey: storeKey) ? "Copied" : "Copy Recovery Key", systemImage: "doc.on.doc") {
                                UIPasteboard.general.string = key
                                revealedKeys.insert(storeKey)
                                message = "Recovery key copied. Store it in a password manager — it is not shown again by the server."
                            }
                        }
                    }
                    if let devicesError = commerce.error(forStore: storeKey) {
                        PanelDivider()
                        Text(devicesError)
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(Palette.warning)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    PanelDivider()
                    devicesList(storeKey: storeKey)
                } else {
                    Text("No account exists on this device for \(storefront.name) yet. Buying a paid package creates one automatically, and it can be restored with a recovery key.")
                        .font(.system(size: 12.5, weight: .medium, design: .rounded))
                        .foregroundStyle(Palette.steel)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if account != nil {
                Text("Signed in on \(storefront.name). Account tokens are stored in the Keychain; the recovery key below is the only way to restore this account on a new device.")
                    .font(.system(size: 11.5, weight: .regular, design: .rounded))
                    .foregroundStyle(Palette.smoke)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
            }
        }
    }

    @ViewBuilder
    private func recoveryKeyRow(storeKey: String, account: StoredAccount) -> some View {
        if let key = account.recoveryKey, !key.isEmpty {
            if revealedKeys.contains(storeKey) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Recovery Key")
                        .font(.system(size: 13.5, weight: .medium, design: .rounded))
                        .foregroundStyle(Palette.steel)
                    Text(key)
                        .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Palette.white)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack {
                    Text("Recovery Key")
                        .font(.system(size: 13.5, weight: .medium, design: .rounded))
                        .foregroundStyle(Palette.steel)
                    Spacer(minLength: 8)
                    Button {
                        revealedKeys.insert(storeKey)
                    } label: {
                        Text("Reveal")
                            .font(.system(size: 12.5, weight: .bold, design: .rounded))
                            .foregroundStyle(SydiaBrand.accent)
                    }
                    .buttonStyle(.plain)
                }
            }
        } else {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.warning)
                    .padding(.top, 1)
                Text("No recovery key is stored for this account. Without it, this device's Keychain is the only way to access purchases.")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(Palette.warning)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder
    private func devicesList(storeKey: String) -> some View {
        let devices = commerce.devices(forStore: storeKey)
        VStack(alignment: .leading, spacing: 8) {
            Text("Bound devices")
                .font(.system(size: 13.5, weight: .medium, design: .rounded))
                .foregroundStyle(Palette.steel)
            if devices.isEmpty {
                Text("No devices listed yet.")
                    .font(.system(size: 12, weight: .regular, design: .rounded))
                    .foregroundStyle(Palette.smoke)
            } else {
                ForEach(devices) { device in
                    HStack(alignment: .center, spacing: 8) {
                        Image(systemName: "iphone")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(SydiaBrand.accent)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(device.displayName)
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                .foregroundStyle(Palette.white)
                                .lineLimit(1)
                            Text("Added \(shortDate(device.createdAt)) · last seen \(shortDate(device.lastSeenAt))")
                                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                                .foregroundStyle(Palette.steel)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 6)
                        Button(role: .destructive) {
                            Task { await revoke(device, storeKey: storeKey) }
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Palette.danger)
                                .frame(width: 28, height: 28)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Revoke \(device.displayName)")
                    }
                    .padding(.vertical, 2)
                }
            }
            Text("Paid downloads require a bound device token. Revoking a device frees a slot; this device re-binds automatically if it was the one revoked.")
                .font(.system(size: 11.5, weight: .regular, design: .rounded))
                .foregroundStyle(Palette.smoke)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private func recoverySection(_ storefront: StorefrontSource) -> some View {
        let storeKey = storefront.id
        VStack(alignment: .leading, spacing: 10) {
            SectionHeading("Restore Account", trailing: storefront.name)
            SydiaInfoPanel {
                Text("Enter a recovery key from another device to rotate the account token on this device. The previous token is invalidated and a new recovery key is issued.")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(Palette.steel)
                    .fixedSize(horizontal: false, vertical: true)
                PanelDivider()
                TextField("", text: $recoveryInput, prompt: Text("rec_…").foregroundStyle(Palette.smoke))
                    .font(.system(size: 13, weight: .medium, design: .monospaced))
                    .foregroundStyle(Palette.white)
                    .tint(SydiaBrand.accent)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .disableAutocorrection(true)
                PanelDivider()
                Button {
                    Haptic.tap()
                    Task { await restoreAccount(storeKey: storeKey) }
                } label: {
                    HStack(spacing: 8) {
                        if busyStore == storeKey {
                            ProgressView().controlSize(.small).tint(Palette.white)
                        } else {
                            Image(systemName: "key.horizontal.fill")
                        }
                        Text(busyStore == storeKey ? "Recovering…" : "Recover Account")
                    }
                }
                .buttonStyle(Stev3SecondaryButtonStyle(height: 44))
                .disabled(busyStore != nil || recoveryInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }

    private func notice(_ message: String, color: Color, symbol: String) -> some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(color)
                .padding(.top, 1)
            Text(message)
                .font(.system(size: 12.5, weight: .medium, design: .rounded))
                .foregroundStyle(color)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .stev3Panel(cornerRadius: 14, fill: color.opacity(0.09))
    }

    private func copiedKey(storeKey: String) -> Bool {
        _ = storeKey
        return false
    }

    private func shortDate(_ raw: String) -> String {
        guard raw.count >= 16 else { return raw.isEmpty ? "—" : raw }
        return String(raw.prefix(16)).replacingOccurrences(of: "T", with: " ")
    }

    // MARK: - Actions

    private func restorePurchases(storeKey: String) async {
        errorMessage = nil
        message = nil
        do {
            let count = try await commerce.restorePurchases(forStore: storeKey)
            message = count > 0
                ? "Restored \(count) purchase\(count == 1 ? "" : "s")."
                : "No purchases were found for this account."
        } catch {
            errorMessage = error.localizedDescription
        }
        await commerce.refreshDevices(forStore: storeKey)
    }

    private func revoke(_ device: AccountDeviceInfo, storeKey: String) async {
        errorMessage = nil
        message = nil
        do {
            try await commerce.revokeDevice(device.deviceID, forStore: storeKey)
            message = "Revoked \(device.displayName)."
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func restoreAccount(storeKey: String) async {
        errorMessage = nil
        message = nil
        busyStore = storeKey
        defer { busyStore = nil }
        do {
            try await commerce.restoreAccount(recoveryKey: recoveryInput, forStore: storeKey)
            recoveryInput = ""
            message = "Account restored on this device. Purchases were refreshed and a new recovery key is stored in the Keychain."
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
