import SwiftUI
import Stev3UI
import SydiaCore

/// Store tab: paid packages from every enabled repository whose server exposes
/// the Sydia store API (`/store/v1`).
struct StoreView: View {
    @Environment(SydiaStore.self) private var store
    @Environment(CommerceModel.self) private var commerce
    @State private var showingAccount = false
    #if DEBUG
    @State private var debugAutoBuyRan = false
    #endif

    private var subtitle: String {
        if commerce.isLoading && commerce.products.isEmpty { return "Loading stores" }
        let count = commerce.products.count
        return "\(count) paid \(count == 1 ? "package" : "packages")"
    }

    private var hasAccount: Bool {
        commerce.activeStorefronts.contains { commerce.account(forStore: $0.id) != nil }
    }

    var body: some View {
        SydiaScreen(onRefresh: { await refresh(force: true) }) {
            SydiaRootHeader(title: "Store", subtitle: subtitle) {
                HStack(spacing: 8) {
                    if hasAccount {
                        Stev3IconButton(systemImage: "person.crop.circle.fill", accessibilityLabel: "Store Account") {
                            showingAccount = true
                        }
                    } else {
                        Stev3IconButton(systemImage: "person.crop.circle", accessibilityLabel: "Store Account") {
                            showingAccount = true
                        }
                    }
                }
            }

            if commerce.isLoading && commerce.products.isEmpty {
                loadingPanel
            } else if commerce.activeStorefronts.isEmpty {
                emptyStore
            } else if commerce.products.isEmpty {
                Stev3EmptyState(
                    systemImage: "bag",
                    title: "No Paid Packages Yet",
                    message: "Repositories with the Sydia store enabled are connected, but none of them list a paid package right now. Free packages remain in Sources and Search."
                )
                ForEach(commerce.activeStorefronts) { storefront in
                    if let error = commerce.error(forStore: storefront.id) {
                        errorPanel(error)
                    }
                }
            } else {
                ForEach(commerce.activeStorefronts) { storefront in
                    let products = commerce.productsByStore[storefront.id] ?? []
                    if !products.isEmpty {
                        SectionHeading(storefront.name, trailing: "\(products.count)")
                        VStack(spacing: 10) {
                            ForEach(products) { product in
                                NavigationLink(value: AppRoute.storeProduct(id: product.id)) {
                                    StoreProductCard(
                                        product: product,
                                        entitlement: commerce.entitlement(for: product)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    if let error = commerce.error(forStore: storefront.id) {
                        errorPanel(error)
                    }
                }
            }

            Text("Paid packages are priced and delivered by each repository's server. Prices are never taken from package files. Purchases are tied to an anonymous Sydia account stored in the Keychain; receipts are Ed25519-signed and verified offline.")
                .font(.system(size: 12, weight: .regular, design: .rounded))
                .foregroundStyle(Palette.smoke)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
                .padding(.top, 2)
        }
        .task(id: store.storefrontSources.map(\.id).joined(separator: "|")) {
            await commerce.refresh(sources: store.storefrontSources)
            #if DEBUG
            await runDebugAutoBuyIfRequested()
            #endif
        }
        .sheet(isPresented: $showingAccount) {
            StoreAccountView()
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    #if DEBUG
    /// Debug-only QA automation hook: `-sydia-debug-buy <package-or-empty>`
    /// runs the real Store purchase (simulated payments only), licensed
    /// download and installer after the store catalog loads. Not compiled into
    /// release builds.
    private func runDebugAutoBuyIfRequested() async {
        let arguments = ProcessInfo.processInfo.arguments
        guard !debugAutoBuyRan, let flag = arguments.firstIndex(of: "-sydia-debug-buy") else { return }
        debugAutoBuyRan = true
        let wanted = flag + 1 < arguments.count && !arguments[flag + 1].hasPrefix("-") ? arguments[flag + 1] : nil
        guard let product = commerce.products.first(where: { wanted == nil || $0.name == wanted }) else { return }
        do {
            let outcome = try await commerce.purchase(product)
            if outcome == .completed {
                let data = try await commerce.download(product)
                try await store.installPaidPackage(product: product, archiveData: data)
            }
        } catch {
            // QA hook: failures are visible through the normal UI state.
        }
    }
    #endif

    private var loadingPanel: some View {
        HStack(spacing: 10) {
            ProgressView()
                .controlSize(.small)
                .tint(SydiaBrand.accent)
            Text("LOADING STORES")
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .tracking(1.2)
                .foregroundStyle(Palette.silver)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .frame(height: 40)
        .stev3Panel(cornerRadius: 12)
    }

    private var emptyStore: some View {
        Stev3EmptyState(
            systemImage: "bag",
            title: "No Store Available",
            message: "None of your enabled repositories answered the Sydia store API. Add repo.sydia.dev or another Sydia repository in Sources, then pull to refresh."
        )
    }

    private func errorPanel(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Palette.warning)
                .padding(.top, 1)
            Text(message)
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(Palette.warning)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .stev3Panel(cornerRadius: 14, fill: Palette.warning.opacity(0.09))
    }

    private func refresh(force: Bool) async {
        await commerce.refresh(sources: store.storefrontSources, force: force)
    }
}

/// Card for one paid product in the Store list.
struct StoreProductCard: View {
    let product: ProductInfo
    let entitlement: EntitlementInfo?

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [SydiaBrand.indigo.opacity(0.85), SydiaBrand.violet.opacity(0.85)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                Image(systemName: "bag.fill")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Palette.white)
            }
            .frame(width: 46, height: 46)

            VStack(alignment: .leading, spacing: 3) {
                Text(product.title)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.white)
                    .lineLimit(1)
                if !product.synopsis.isEmpty {
                    Text(product.synopsis)
                        .font(.system(size: 12.5, weight: .regular, design: .rounded))
                        .foregroundStyle(Palette.steel)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                Text(metaLine.uppercased())
                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                    .tracking(0.6)
                    .foregroundStyle(Palette.smoke)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            VStack(alignment: .trailing, spacing: 6) {
                if entitlement != nil {
                    Stev3Tag("Owned", color: Palette.success)
                } else {
                    PriceBadge(text: product.formattedPrice)
                }
                Stev3Chevron()
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .stev3Panel(cornerRadius: 16)
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var metaLine: String {
        var parts: [String] = []
        if !product.version.isEmpty { parts.append("v\(product.version)") }
        if !product.section.isEmpty { parts.append(product.section) }
        parts.append(product.storeName)
        return parts.joined(separator: " · ")
    }
}

/// Accent capsule showing a server-priced amount (e.g. `$2.99`).
struct PriceBadge: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .heavy, design: .rounded))
            .foregroundStyle(Palette.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                Capsule().fill(
                    LinearGradient(
                        colors: [SydiaBrand.indigo, SydiaBrand.violet],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
            )
            .overlay(Capsule().strokeBorder(Palette.hairlineStrong, lineWidth: 1))
            .accessibilityLabel("Price \(text)")
    }
}

private struct CheckoutRequest: Identifiable {
    let id = UUID()
    let url: URL
}

/// Product detail + purchase / restore / licensed download screen.
struct StoreProductView: View {
    @Environment(SydiaStore.self) private var store
    @Environment(CommerceModel.self) private var commerce
    let productID: String

    @State private var checkout: CheckoutRequest?
    @State private var errorMessage: String?
    @State private var infoMessage: String?
    @State private var isPurchasing = false
    @State private var isInstalling = false
    @State private var isChecking = false
    @State private var isRestoring = false

    private var product: ProductInfo? { commerce.product(id: productID) }
    private var entitlement: EntitlementInfo? { product.flatMap { commerce.entitlement(for: $0) } }
    private var installed: InstalledPackage? { product.flatMap { store.installedRecord(named: $0.name) } }
    private var meta: StoreMeta? { product.flatMap { commerce.meta(for: $0.storeKey) } }
    private var pendingOrder: PendingOrder? { commerce.pendingOrders[productID] }

    var body: some View {
        ZStack {
            Stev3Background()
            if let product {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        header(product)
                        if let errorMessage { messagePanel(errorMessage, color: Palette.danger, symbol: "exclamationmark.triangle.fill") }
                        if let infoMessage { messagePanel(infoMessage, color: SydiaBrand.accent, symbol: "info.circle.fill") }
                        actions(product, entitlement: entitlement)
                        if let entitlement { ownershipSection(entitlement) }
                        if let installed { installedSection(installed, candidate: product) }
                        detailsSection(product)
                        storeSection(product)
                        if let account = commerce.account(forStore: product.storeKey) {
                            Text("Account \(account.accountID) · recovery key saved in Store Account. Keep the recovery key somewhere safe: it is the only way to restore purchases on another device.")
                                .font(.system(size: 12, weight: .regular, design: .rounded))
                                .foregroundStyle(Palette.smoke)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.horizontal, 4)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 36)
                    .frame(maxWidth: 720)
                    .frame(maxWidth: .infinity)
                }
            } else {
                Stev3EmptyState(
                    systemImage: "bag",
                    title: "Product Unavailable",
                    message: "This paid package is no longer listed by its store."
                )
                .padding(16)
            }
        }
        .navigationTitle(product?.title ?? "Store")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Palette.ink, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .sheet(item: $checkout) { request in
            SafariView(url: request.url)
                .ignoresSafeArea()
                .onDisappear {
                    guard let product else { return }
                    Task { await checkPending(product) }
                }
        }
    }

    // MARK: - Header

    private func header(_ product: ProductInfo) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [SydiaBrand.indigo.opacity(0.9), SydiaBrand.violet.opacity(0.9)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    Image(systemName: "bag.fill")
                        .font(.system(size: 26, weight: .bold))
                        .foregroundStyle(Palette.white)
                }
                .frame(width: 66, height: 66)
                VStack(alignment: .leading, spacing: 4) {
                    Text(product.title)
                        .font(.system(size: 21, weight: .heavy, design: .rounded))
                        .foregroundStyle(Palette.white)
                        .lineLimit(2)
                    Text(product.name)
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(Palette.steel)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    HStack(spacing: 6) {
                        if !product.version.isEmpty { Stev3Tag("v\(product.version)", color: SydiaBrand.accent) }
                        if entitlement != nil {
                            Stev3Tag("Owned", color: Palette.success)
                        } else {
                            PriceBadge(text: product.formattedPrice)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            if !product.synopsis.isEmpty {
                Text(product.synopsis)
                    .font(.system(size: 14.5, weight: .medium, design: .rounded))
                    .foregroundStyle(Palette.silver)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 6) {
                Image(systemName: "checkmark.shield.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(SydiaBrand.accent)
                Text("Server-priced · signed receipt · licensed download")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(Palette.steel)
                Spacer(minLength: 0)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .stev3Panel(cornerRadius: 20)
    }

    // MARK: - Actions

    @ViewBuilder
    private func actions(_ product: ProductInfo, entitlement: EntitlementInfo?) -> some View {
        VStack(spacing: 10) {
            if entitlement != nil {
                installButton(product)
            } else if meta?.simulatedPayments == true {
                primaryButton(
                    "Buy with test payment — \(product.formattedPrice)",
                    systemImage: "creditcard.fill",
                    busy: isPurchasing
                ) {
                    Task { await buy(product) }
                }
            } else if meta?.checkoutConfigured == true {
                primaryButton(
                    "Buy — \(product.formattedPrice)",
                    systemImage: "creditcard.fill",
                    busy: isPurchasing
                ) {
                    Task { await buy(product) }
                }
            } else {
                Button {} label: {
                    Label("Checkout unavailable", systemImage: "lock.fill")
                }
                .buttonStyle(Stev3PrimaryButtonStyle())
                .disabled(true)
                .opacity(0.55)
                Text("This repository has commerce enabled but no checkout provider configured yet, so purchases cannot be started from the app. The repository owner needs to configure Stripe Checkout (or another payment adapter) on sydia-server.")
                    .font(.system(size: 12, weight: .regular, design: .rounded))
                    .foregroundStyle(Palette.smoke)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 4)
            }

            if pendingOrder != nil && entitlement == nil {
                Button {
                    Haptic.tap()
                    Task { await checkPending(product) }
                } label: {
                    HStack(spacing: 8) {
                        if isChecking {
                            ProgressView().controlSize(.small).tint(Palette.white)
                        } else {
                            Image(systemName: "arrow.clockwise")
                        }
                        Text(isChecking ? "Checking payment…" : "Check Payment Status")
                    }
                }
                .buttonStyle(Stev3SecondaryButtonStyle(height: 46))
                .disabled(isChecking)
            }

            Button {
                Haptic.tap()
                Task { await restore(product) }
            } label: {
                HStack(spacing: 8) {
                    if isRestoring {
                        ProgressView().controlSize(.small).tint(Palette.white)
                    } else {
                        Image(systemName: "arrow.clockwise.circle")
                    }
                    Text(isRestoring ? "Restoring Purchases…" : "Restore Purchases")
                }
            }
            .buttonStyle(Stev3SecondaryButtonStyle(height: 46))
            .disabled(isRestoring)
        }
    }

    private func installButton(_ product: ProductInfo) -> some View {
        Button {
            Haptic.tap()
            Task { await install(product) }
        } label: {
            HStack(spacing: 8) {
                if isInstalling {
                    ProgressView().controlSize(.small).tint(Palette.white)
                } else {
                    Image(systemName: installed == nil ? "arrow.down.circle.fill" : "arrow.clockwise")
                }
                Text(installTitle(product))
            }
        }
        .buttonStyle(Stev3PrimaryButtonStyle())
        .disabled(isInstalling)
        .opacity(isInstalling ? 0.7 : 1)
    }

    private func installTitle(_ product: ProductInfo) -> String {
        if isInstalling { return "Downloading & Installing…" }
        if let installed {
            return "Reinstall \(product.version.isEmpty ? installed.record.versionString : product.version)"
        }
        return "Download & Install\(product.version.isEmpty ? "" : " \(product.version)")"
    }

    private func primaryButton(_ title: String, systemImage: String, busy: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptic.tap()
            action()
        } label: {
            HStack(spacing: 8) {
                if busy {
                    ProgressView().controlSize(.small).tint(Palette.white)
                } else {
                    Image(systemName: systemImage)
                }
                Text(busy ? "Starting checkout…" : title)
            }
        }
        .buttonStyle(Stev3PrimaryButtonStyle())
        .disabled(busy)
        .opacity(busy ? 0.7 : 1)
    }

    // MARK: - Ownership / installed

    private func ownershipSection(_ entitlement: EntitlementInfo) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeading("Purchase")
            SydiaInfoPanel {
                HStack(spacing: 8) {
                    Image(systemName: entitlement.receiptVerified ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(entitlement.receiptVerified ? Palette.success : Palette.warning)
                    Text(entitlement.receiptVerified
                        ? "Receipt verified offline (Ed25519)"
                        : "Receipt could not be verified with this store's key")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(entitlement.receiptVerified ? Palette.success : Palette.warning)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                PanelDivider()
                Stev3LabeledRow("Order", value: entitlement.orderID, monospaced: true)
                PanelDivider()
                Stev3LabeledRow("Store", value: product?.storeName ?? "")
                PanelDivider()
                Stev3LabeledRow("Payment", value: paymentLabel)
            }
        }
    }

    private var paymentLabel: String {
        guard let meta else { return "—" }
        if meta.simulatedPayments { return "Simulated (development)" }
        if meta.paymentProvider == "stripe" { return "Stripe Checkout" }
        return "External webhook"
    }

    private func installedSection(_ installed: InstalledPackage, candidate: ProductInfo) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeading("Installed")
            SydiaInfoPanel {
                Stev3LabeledRow("Installed Version", value: installed.record.versionString, monospaced: true)
                PanelDivider()
                Stev3LabeledRow("Installed On", value: installed.installedAt.formatted(date: .abbreviated, time: .omitted))
                PanelDivider()
                Stev3LabeledRow("Backend", value: store.installerIsSimulated ? "Simulation" : store.installerName)
            }
        }
    }

    // MARK: - Details

    private func detailsSection(_ product: ProductInfo) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeading("Details")
            SydiaInfoPanel {
                if !product.version.isEmpty {
                    Stev3LabeledRow("Version", value: product.version, monospaced: true)
                    PanelDivider()
                }
                Stev3LabeledRow("Package", value: product.name, monospaced: true)
                PanelDivider()
                if !product.architecture.isEmpty {
                    Stev3LabeledRow("Architecture", value: product.architecture, monospaced: true)
                    PanelDivider()
                }
                if !product.section.isEmpty {
                    Stev3LabeledRow("Section", value: product.section)
                    PanelDivider()
                }
                if product.sizeBytes > 0 {
                    Stev3LabeledRow("Download Size", value: formattedByteCount(Int(product.sizeBytes)))
                    PanelDivider()
                }
                if let installed = product.installedSizeKiB {
                    Stev3LabeledRow("Installed Size", value: formattedInstalledSize(kib: installed))
                    PanelDivider()
                }
                if let depends = product.depends, !depends.isEmpty {
                    Stev3LabeledRow("Depends", value: depends, monospaced: true)
                }
            }
        }
    }

    private func storeSection(_ product: ProductInfo) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeading("Store")
            SydiaInfoPanel {
                Stev3LabeledRow("Repository", value: "\(product.storeName) · \(product.repo)")
                PanelDivider()
                Stev3LabeledRow("Checkout", value: meta?.checkoutConfigured == true ? "Hosted checkout" : (meta?.simulatedPayments == true ? "Simulated test payments" : "Not configured"))
                PanelDivider()
                Stev3LabeledRow("Device binding", value: meta?.deviceBindingRequired == true ? "Required" : "Optional")
                if let meta {
                    PanelDivider()
                    Stev3LabeledRow("Account devices", value: "\(commerce.devices(forStore: product.storeKey).count) of \(meta.maxDevicesPerAccount)")
                }
            }
        }
    }

    private func messagePanel(_ message: String, color: Color, symbol: String) -> some View {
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

    // MARK: - Actions

    private func buy(_ product: ProductInfo) async {
        isPurchasing = true
        errorMessage = nil
        infoMessage = nil
        defer { isPurchasing = false }
        do {
            let outcome = try await commerce.purchase(product)
            switch outcome {
            case .completed:
                infoMessage = "Payment complete. Your signed receipt is verified and the package is ready to install."
            case .checkout(let url, _):
                checkout = CheckoutRequest(url: url)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func checkPending(_ product: ProductInfo) async {
        guard !isChecking else { return }
        isChecking = true
        errorMessage = nil
        defer { isChecking = false }
        let paid = await commerce.checkoutFinished(product)
        if paid {
            infoMessage = "Payment confirmed. Your signed receipt is verified and the package is ready to install."
        } else {
            infoMessage = "Payment is not confirmed yet. If you completed checkout, wait a moment and tap Check Payment Status."
        }
    }

    private func restore(_ product: ProductInfo) async {
        isRestoring = true
        errorMessage = nil
        infoMessage = nil
        defer { isRestoring = false }
        do {
            let count = try await commerce.restorePurchases(forStore: product.storeKey)
            infoMessage = count > 0
                ? "Restored \(count) purchase\(count == 1 ? "" : "s")."
                : "No purchases were found for the account on this device."
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func install(_ product: ProductInfo) async {
        isInstalling = true
        errorMessage = nil
        infoMessage = nil
        defer { isInstalling = false }
        do {
            let data = try await commerce.download(product)
            try await store.installPaidPackage(product: product, archiveData: data)
            infoMessage = store.installerIsSimulated
                ? "Installed \(product.title) \(product.version) in Sydia's simulated registry. No system files were modified."
                : "Installed \(product.title) \(product.version) with \(store.installerName)."
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
