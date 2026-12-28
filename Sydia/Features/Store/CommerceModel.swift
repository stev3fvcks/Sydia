import CryptoKit
import Foundation
import Observation
import UIKit

/// Account credentials persisted in the Keychain for one storefront.
struct StoredAccount: Sendable, Equatable {
    let accountID: String
    var token: String
    var recoveryKey: String?
    var deviceToken: String?
}

struct PendingOrder: Sendable, Equatable {
    let orderID: String
    let storeKey: String
    let productKey: String
}

enum PurchaseOutcome: Sendable, Equatable {
    /// Payment completed immediately (simulated development payments).
    case completed
    /// Open this hosted checkout URL, then confirm the order.
    case checkout(URL, orderID: String)
}

/// App-level commerce state: storefronts, paid catalog, anonymous accounts,
/// Keychain-backed credentials, account-bound devices, orders and receipts.
///
/// All methods run on the main actor and use `SydiaService` for network work.
@MainActor
@Observable
final class CommerceModel {
    private(set) var storefronts: [StorefrontSource] = []
    private(set) var metaByStore: [String: StoreMeta] = [:]
    private(set) var productsByStore: [String: [ProductInfo]] = [:]
    private(set) var entitlementsByStore: [String: [String: EntitlementInfo]] = [:]
    private(set) var accounts: [String: StoredAccount] = [:]
    private(set) var devicesByStore: [String: [AccountDeviceInfo]] = [:]
    private(set) var errorByStore: [String: String] = [:]
    private(set) var pendingOrders: [String: PendingOrder] = [:]
    private(set) var verifyingProductIDs: Set<String> = []
    private(set) var isLoading = false
    private(set) var lastRefresh: Date?

    /// Every paid product across active storefronts.
    var products: [ProductInfo] {
        activeStorefronts.flatMap { productsByStore[$0.id] ?? [] }
    }

    /// Storefronts whose server reports commerce enabled.
    var activeStorefronts: [StorefrontSource] {
        storefronts.filter { metaByStore[$0.id]?.enabled == true }
    }

    func product(id: String) -> ProductInfo? {
        products.first { $0.id == id }
    }

    func meta(for storeKey: String) -> StoreMeta? {
        metaByStore[storeKey]
    }

    func storeName(for storeKey: String) -> String {
        storefronts.first { $0.id == storeKey }?.name ?? (URL(string: storeKey)?.host ?? "Store")
    }

    func account(forStore storeKey: String) -> StoredAccount? {
        accounts[storeKey]
    }

    func recoveryKey(forStore storeKey: String) -> String? {
        accounts[storeKey]?.recoveryKey
    }

    func devices(forStore storeKey: String) -> [AccountDeviceInfo] {
        devicesByStore[storeKey] ?? []
    }

    func entitlement(for product: ProductInfo) -> EntitlementInfo? {
        entitlementsByStore[product.storeKey]?[product.entitlementKey]
    }

    func ownedCount(forStore storeKey: String) -> Int {
        entitlementsByStore[storeKey]?.count ?? 0
    }

    func error(forStore storeKey: String) -> String? {
        errorByStore[storeKey]
    }

    func isVerifying(_ product: ProductInfo) -> Bool {
        verifyingProductIDs.contains(product.id)
    }

    // MARK: - Loading

    private struct StorefrontLoad: Sendable {
        let source: StorefrontSource
        let account: StoredAccount?
        let meta: StoreMeta?
        let products: [ProductInfo]?
        let entitlements: [EntitlementInfo]?
        let devices: [AccountDeviceInfo]?
        let error: String?
    }

    /// Load store metadata, paid catalogs and (when an account exists)
    /// entitlements for every enabled repository source, concurrently. Sources
    /// that do not expose a Sydia store are skipped silently.
    func refresh(sources: [StorefrontSource], force: Bool = false) async {
        let now = Date()
        if !force,
           let lastRefresh,
           now.timeIntervalSince(lastRefresh) < 30,
           sources.map(\.id) == storefronts.map(\.id) {
            return
        }
        if sources.map(\.id) != storefronts.map(\.id) {
            storefronts = sources
        }
        isLoading = true
        defer {
            isLoading = false
            lastRefresh = Date()
        }

        let existingAccounts: [String: StoredAccount] = sources.reduce(into: [:]) { result, source in
            if let account = accounts[source.id] ?? loadAccount(storeKey: source.id) {
                result[source.id] = account
                accounts[source.id] = account
            }
        }

        await withTaskGroup(of: StorefrontLoad.self) { group in
            for source in sources {
                let account = existingAccounts[source.id]
                group.addTask {
                    await Self.loadStorefront(source, account: account)
                }
            }
            for await loaded in group {
                let key = loaded.source.id
                if let meta = loaded.meta {
                    metaByStore[key] = meta
                }
                if let products = loaded.products {
                    productsByStore[key] = products
                }
                if let account = loaded.account {
                    accounts[key] = account
                }
                if let entitlements = loaded.entitlements {
                    entitlementsByStore[key] = dictionary(entitlements)
                }
                if let devices = loaded.devices {
                    devicesByStore[key] = devices
                }
                if let error = loaded.error {
                    errorByStore[key] = error
                } else if loaded.meta?.enabled == true {
                    errorByStore[key] = nil
                }
            }
        }

        // Drop cached stores that are no longer present.
        let activeIDs = Set(sources.map(\.id))
        for key in metaByStore.keys where !activeIDs.contains(key) {
            metaByStore[key] = nil
            productsByStore[key] = nil
            entitlementsByStore[key] = nil
            errorByStore[key] = nil
            devicesByStore[key] = nil
        }
    }

    private nonisolated static func loadStorefront(
        _ source: StorefrontSource,
        account: StoredAccount?
    ) async -> StorefrontLoad {
        let service = SydiaService(baseURL: source.baseURL)
        let storeMeta: StoreMeta
        do {
            storeMeta = try await service.meta()
        } catch {
            // Not a Sydia store (or offline): keep any previous cached catalog
            // for this source and do not surface noise.
            return StorefrontLoad(source: source, account: account, meta: nil, products: nil, entitlements: nil, devices: nil, error: nil)
        }
        guard storeMeta.enabled else {
            return StorefrontLoad(source: source, account: account, meta: storeMeta, products: [], entitlements: [], devices: [], error: nil)
        }
        var loadedProducts: [ProductInfo]?
        var errorText: String?
        do {
            loadedProducts = try await service.products(storeName: source.name)
        } catch {
            // A server running an older store API (meta exists, /products does
            // not) is treated as having no paid catalog rather than an error.
            if error.localizedDescription.localizedCaseInsensitiveContains("not found") {
                loadedProducts = []
            } else {
                errorText = "Paid catalog failed to load: \(error.localizedDescription)"
            }
        }
        var loadedEntitlements: [EntitlementInfo]?
        var loadedDevices: [AccountDeviceInfo]?
        if let account {
            do {
                loadedEntitlements = try await service.entitlements(
                    accountToken: account.token,
                    publicKey: storeMeta.receiptPublicKey
                )
            } catch {
                if errorText == nil {
                    errorText = "Could not verify purchases: \(error.localizedDescription)"
                }
            }
            if let devices = try? await service.devices(accountToken: account.token) {
                loadedDevices = devices
            }
        }
        return StorefrontLoad(
            source: source,
            account: account,
            meta: storeMeta,
            products: loadedProducts,
            entitlements: loadedEntitlements,
            devices: loadedDevices,
            error: errorText
        )
    }

    private func dictionary(_ entitlements: [EntitlementInfo]) -> [String: EntitlementInfo] {
        Dictionary(uniqueKeysWithValues: entitlements.map { ($0.entitlementKey, $0) })
    }

    // MARK: - Purchases

    /// Buy a product: creates an anonymous account + device binding on first
    /// use, creates the server-priced order and starts checkout.
    func purchase(_ product: ProductInfo) async throws -> PurchaseOutcome {
        guard let storeMeta = metaByStore[product.storeKey], storeMeta.enabled else {
            throw StoreServiceError(code: -1, message: "This store is not available right now.")
        }
        var account = try await ensureAccount(forStore: product.storeKey)
        let service = try service(forStore: product.storeKey)
        if storeMeta.simulatedPayments {
            let order = try await service.createOrder(
                accountToken: account.token,
                repo: product.repo,
                product: product.name
            )
            _ = try await service.simulatePayment(
                accountToken: account.token,
                orderID: order.orderID,
                publicKey: storeMeta.receiptPublicKey
            )
            try await refreshEntitlements(storeKey: product.storeKey, account: &account)
            return .completed
        }
        guard storeMeta.checkoutConfigured else {
            throw StoreServiceError(
                code: -1,
                message: "This store has no checkout provider configured yet. The repository owner needs to configure Stripe Checkout (or another payment adapter)."
            )
        }
        let order = try await service.createOrder(
            accountToken: account.token,
            repo: product.repo,
            product: product.name
        )
        guard let checkout = order.checkoutURL,
              let url = URL(string: checkout),
              url.scheme?.lowercased() == "https"
        else {
            throw StoreServiceError(code: -1, message: "The store did not return a valid checkout URL.")
        }
        pendingOrders[product.id] = PendingOrder(
            orderID: order.orderID,
            storeKey: product.storeKey,
            productKey: product.name
        )
        return .checkout(url, orderID: order.orderID)
    }

    /// Called after the hosted checkout sheet is dismissed (or from the
    /// "Check payment status" button). Polls the order briefly until the
    /// payment provider webhook has marked it paid.
    @discardableResult
    func checkoutFinished(_ product: ProductInfo, attempts: Int = 10) async -> Bool {
        guard let pending = pendingOrders[product.id],
              var account = accounts[pending.storeKey] ?? loadAccount(storeKey: pending.storeKey)
        else { return false }
        accounts[pending.storeKey] = account
        verifyingProductIDs.insert(product.id)
        defer { verifyingProductIDs.remove(product.id) }
        guard let service = try? service(forStore: pending.storeKey) else { return false }
        for attempt in 0..<max(1, attempts) {
            if attempt > 0 {
                try? await Task.sleep(for: .seconds(1))
            }
            if let order = try? await service.order(accountToken: account.token, orderID: pending.orderID),
               order.isPaid {
                pendingOrders[product.id] = nil
                try? await refreshEntitlements(storeKey: pending.storeKey, account: &account)
                return true
            }
        }
        return false
    }

    /// Restore purchases for the stored account of a storefront.
    @discardableResult
    func restorePurchases(forStore storeKey: String) async throws -> Int {
        guard var account = accounts[storeKey] ?? loadAccount(storeKey: storeKey) else {
            throw StoreServiceError(
                code: -1,
                message: "No Sydia account exists on this device yet. Purchase a package or restore an account with its recovery key."
            )
        }
        accounts[storeKey] = account
        try await refreshEntitlements(storeKey: storeKey, account: &account)
        return ownedCount(forStore: storeKey)
    }

    /// Download a licensed `.deb` for an owned product, verifying its size and
    /// SHA-256 against the store catalog before handing the bytes to the app.
    func download(_ product: ProductInfo) async throws -> Data {
        guard metaByStore[product.storeKey]?.enabled == true else {
            throw StoreServiceError(code: -1, message: "This store is not available right now.")
        }
        var account = try await ensureAccount(forStore: product.storeKey)
        let service = try service(forStore: product.storeKey)
        func fetch() async throws -> Data {
            try await service.download(
                accountToken: account.token,
                deviceToken: account.deviceToken,
                repo: product.repo,
                name: product.name,
                version: product.version,
                architecture: product.architecture
            )
        }
        let data: Data
        do {
            data = try await fetch()
        } catch let error as StoreServiceError where error.isDeviceRequired || error.isUnauthorized {
            // Device token was revoked or the account was recovered elsewhere:
            // re-bind this device once and retry.
            account = try await bindDevice(storeKey: product.storeKey, account: account)
            data = try await fetch()
        }
        if product.sizeBytes > 0, Int64(data.count) != product.sizeBytes {
            throw StoreServiceError(
                code: -1,
                message: "Downloaded package failed its size check (\(data.count) bytes, expected \(product.sizeBytes))."
            )
        }
        if let expected = product.sha256?.lowercased(), !expected.isEmpty {
            let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            guard digest == expected else {
                throw StoreServiceError(code: -1, message: "Downloaded package failed its SHA-256 checksum.")
            }
        }
        return data
    }

    // MARK: - Account recovery & device management

    /// Rotate the account token using a recovery key, bind this device and
    /// refresh purchases.
    func restoreAccount(recoveryKey: String, forStore storeKey: String) async throws {
        let key = recoveryKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else {
            throw StoreServiceError(code: -1, message: "Enter the recovery key shown when the account was created.")
        }
        let service = try service(forStore: storeKey)
        let credentials = try await service.recoverAccount(recoveryKey: key)
        var account = StoredAccount(
            accountID: credentials.accountID,
            token: credentials.accountToken,
            recoveryKey: credentials.recoveryKey,
            deviceToken: nil
        )
        saveAccount(account, storeKey: storeKey)
        accounts[storeKey] = account
        account = try await bindDevice(storeKey: storeKey, account: account)
        try await refreshEntitlements(storeKey: storeKey, account: &account)
        await refreshDevices(forStore: storeKey)
    }

    func refreshDevices(forStore storeKey: String) async {
        guard let account = accounts[storeKey] ?? loadAccount(storeKey: storeKey) else {
            devicesByStore[storeKey] = []
            return
        }
        accounts[storeKey] = account
        guard let service = try? service(forStore: storeKey) else { return }
        do {
            devicesByStore[storeKey] = try await service.devices(accountToken: account.token)
        } catch {
            errorByStore[storeKey] = "Could not list devices: \(error.localizedDescription)"
        }
    }

    func revokeDevice(_ deviceID: String, forStore storeKey: String) async throws {
        guard var account = accounts[storeKey] ?? loadAccount(storeKey: storeKey) else {
            throw StoreServiceError(code: -1, message: "No account is available for this store.")
        }
        accounts[storeKey] = account
        let service = try service(forStore: storeKey)
        try await service.removeDevice(accountToken: account.token, deviceID: deviceID)
        if storedDeviceID(forStore: storeKey) == deviceID {
            account.deviceToken = nil
            saveAccount(account, storeKey: storeKey)
            accounts[storeKey] = account
        }
        await refreshDevices(forStore: storeKey)
    }

    // MARK: - Credentials & Keychain

    private func ensureAccount(forStore storeKey: String) async throws -> StoredAccount {
        if var existing = accounts[storeKey] ?? loadAccount(storeKey: storeKey) {
            accounts[storeKey] = existing
            if existing.deviceToken?.isEmpty ?? true {
                existing = try await bindDevice(storeKey: storeKey, account: existing)
            }
            return existing
        }
        let service = try service(forStore: storeKey)
        let credentials = try await service.createAccount()
        var account = StoredAccount(
            accountID: credentials.accountID,
            token: credentials.accountToken,
            recoveryKey: credentials.recoveryKey,
            deviceToken: nil
        )
        saveAccount(account, storeKey: storeKey)
        accounts[storeKey] = account
        // Best effort device binding: an account is still usable (and can be
        // recovered) even if binding fails temporarily.
        account = try await bindDevice(storeKey: storeKey, account: account)
        return account
    }

    private func bindDevice(storeKey: String, account: StoredAccount) async throws -> StoredAccount {
        var updated = account
        let deviceID = deviceID(forStore: storeKey)
        let service = try service(forStore: storeKey)
        let registration = try await service.registerDevice(
            accountToken: account.token,
            deviceID: deviceID,
            name: UIDevice.current.name
        )
        updated.deviceToken = registration.deviceToken
        saveAccount(updated, storeKey: storeKey)
        accounts[storeKey] = updated
        return updated
    }

    private func refreshEntitlements(storeKey: String, account: inout StoredAccount) async throws {
        guard let storeMeta = metaByStore[storeKey] else { return }
        let service = try service(forStore: storeKey)
        let entitlements = try await service.entitlements(
            accountToken: account.token,
            publicKey: storeMeta.receiptPublicKey
        )
        entitlementsByStore[storeKey] = dictionary(entitlements)
        errorByStore[storeKey] = nil
    }

    private func service(forStore storeKey: String) throws -> SydiaService {
        guard let url = URL(string: storeKey) else {
            throw StoreServiceError(code: -1, message: "Invalid store address.")
        }
        return SydiaService(baseURL: url)
    }

    private func loadAccount(storeKey: String) -> StoredAccount? {
        guard let token = SydiaKeychain.string(for: "account.token.\(storeKey)"), !token.isEmpty else {
            return nil
        }
        return StoredAccount(
            accountID: SydiaKeychain.string(for: "account.id.\(storeKey)") ?? "",
            token: token,
            recoveryKey: SydiaKeychain.string(for: "account.recovery.\(storeKey)"),
            deviceToken: SydiaKeychain.string(for: "device.token.\(storeKey)")
        )
    }

    private func saveAccount(_ account: StoredAccount, storeKey: String) {
        SydiaKeychain.setString(account.accountID, for: "account.id.\(storeKey)")
        SydiaKeychain.setString(account.token, for: "account.token.\(storeKey)")
        SydiaKeychain.setString(account.recoveryKey, for: "account.recovery.\(storeKey)")
        SydiaKeychain.setString(account.deviceToken, for: "device.token.\(storeKey)")
    }

    private func deviceID(forStore storeKey: String) -> String {
        if let existing = SydiaKeychain.string(for: "device.id.\(storeKey)"), existing.count >= 4 {
            return existing
        }
        let generated = UUID().uuidString.lowercased()
        SydiaKeychain.setString(generated, for: "device.id.\(storeKey)")
        return generated
    }

    private func storedDeviceID(forStore storeKey: String) -> String? {
        SydiaKeychain.string(for: "device.id.\(storeKey)")
    }
}
