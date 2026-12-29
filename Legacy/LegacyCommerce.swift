import Foundation
import SydiaCore
import SydiaSDK
import UIKit

extension Notification.Name {
    static let legacyCommerceChanged = Notification.Name("SydiaLegacy.commerceChanged")
}

struct LegacyStoreMeta {
    let enabled: Bool
    let currency: String
    let receiptPublicKey: String
    let simulatedPayments: Bool
    let webhookConfigured: Bool
    let paymentProvider: String
    let checkoutConfigured: Bool
    let deviceBindingRequired: Bool
    let maxDevicesPerAccount: Int

    init(dictionary: [String: Any]) {
        enabled = dictionary["enabled"] as? Bool ?? false
        currency = dictionary["currency"] as? String ?? "USD"
        receiptPublicKey = dictionary["receipt_public_key"] as? String ?? ""
        simulatedPayments = dictionary["simulated_payments"] as? Bool ?? false
        webhookConfigured = dictionary["webhook_configured"] as? Bool ?? false
        paymentProvider = dictionary["payment_provider"] as? String ?? "webhook"
        checkoutConfigured = dictionary["checkout_configured"] as? Bool ?? false
        deviceBindingRequired = dictionary["device_binding_required"] as? Bool ?? false
        maxDevicesPerAccount = dictionary["max_devices_per_account"] as? Int ?? 5
    }
}

enum LegacyPurchaseOutcome {
    case completed
    case checkout(URL, orderID: String)
}

struct LegacyError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

/// Store client for the iOS 12+ legacy app, backed by the Objective-C
/// `sydia-sdk` core (no StoreKit, no APNs).
final class LegacyCommerce {
    static let shared = LegacyCommerce()
    static let defaultBaseURL = URL(string: "https://repo.sydia.dev")!

    private let accountIDKey = "legacy.account.id"
    private let accountTokenKey = "legacy.account.token"
    private let recoveryKeyKey = "legacy.account.recovery"
    private let deviceIDKey = "legacy.device.id"
    private let deviceTokenKey = "legacy.device.token"

    private(set) var meta: LegacyStoreMeta?
    private(set) var products: [SydiaProduct] = []
    private(set) var entitlements: [String: SydiaEntitlement] = [:]
    private(set) var devices: [SydiaAccountDevice] = []
    private(set) var lastError: String?
    private(set) var isLoading = false

    /// Store origin; defaults to the official repo. A debug/QA override can be
    /// set with `defaults write dev.sydia.app.legacy SydiaLegacyStoreBaseURL …`.
    var baseURL: URL {
        if let raw = UserDefaults.standard.string(forKey: "SydiaLegacyStoreBaseURL"),
           let url = URL(string: raw),
           let scheme = url.scheme?.lowercased(),
           scheme == "https" || (scheme == "http" && ["127.0.0.1", "localhost", "::1"].contains(url.host ?? "")) {
            return url
        }
        return Self.defaultBaseURL
    }

    var accountID: String? { LegacyKeychain.string(for: accountIDKey) }
    var accountToken: String? { LegacyKeychain.string(for: accountTokenKey) }
    var recoveryKey: String? { LegacyKeychain.string(for: recoveryKeyKey) }
    var storedDeviceToken: String? { LegacyKeychain.string(for: deviceTokenKey) }
    var hasAccount: Bool { accountToken != nil }

    var deviceID: String {
        if let existing = LegacyKeychain.string(for: deviceIDKey), existing.count >= 4 { return existing }
        let generated = UUID().uuidString.lowercased()
        LegacyKeychain.setString(generated, for: deviceIDKey)
        return generated
    }

    private func makeClient(accountToken: String? = nil, deviceToken: String? = nil) -> SydiaStoreClient {
        let client = SydiaStoreClient(baseURL: baseURL)
        if let token = accountToken ?? self.accountToken { client.updateAccountToken(token) }
        if let token = deviceToken ?? self.storedDeviceToken { client.updateDeviceToken(token) }
        return client
    }

    private func notify() {
        if Thread.isMainThread {
            NotificationCenter.default.post(name: .legacyCommerceChanged, object: nil)
        } else {
            DispatchQueue.main.async { [weak self] in self?.notify() }
        }
    }

    private func error(_ error: Error) -> Error {
        if let ns = error as NSError? { return LegacyError(message: ns.localizedDescription) }
        return error
    }

    func isOwned(_ product: SydiaProduct) -> Bool {
        entitlements["\(product.repo)/\(product.name)"] != nil
    }

    func entitlement(for product: SydiaProduct) -> SydiaEntitlement? {
        entitlements["\(product.repo)/\(product.name)"]
    }

    // MARK: - Refresh catalog / entitlements

    func refresh(completion: ((Error?) -> Void)? = nil) {
        if isLoading { completion?(nil); return }
        isLoading = true
        lastError = nil
        let client = makeClient()
        client.fetchMeta { [weak self] dictionary, error in
            DispatchQueue.main.async {
                guard let self else { return }
                if let error {
                    self.isLoading = false
                    self.lastError = error.localizedDescription
                    self.notify()
                    completion?(self.error(error))
                    return
                }
                let meta = LegacyStoreMeta(dictionary: dictionary ?? [:])
                self.meta = meta
                guard meta.enabled else {
                    self.products = []
                    self.entitlements = [:]
                    self.isLoading = false
                    self.notify()
                    completion?(nil)
                    return
                }
                client.fetchAllProducts { products, error in
                    DispatchQueue.main.async {
                        if let error {
                            self.isLoading = false
                            self.lastError = error.localizedDescription
                            self.notify()
                            completion?(self.error(error))
                            return
                        }
                        self.products = products ?? []
                        if self.accountToken != nil {
                            let entitled = self.makeClient()
                            entitled.fetchEntitlements { list, error in
                                DispatchQueue.main.async {
                                    self.isLoading = false
                                    if let error {
                                        self.lastError = error.localizedDescription
                                    } else {
                                        self.setEntitlements(list ?? [])
                                    }
                                    self.notify()
                                    completion?(error.map { self.error($0) })
                                }
                            }
                        } else {
                            self.entitlements = [:]
                            self.isLoading = false
                            self.notify()
                            completion?(nil)
                        }
                    }
                }
            }
        }
    }

    private func setEntitlements(_ list: [SydiaEntitlement]) {
        var map: [String: SydiaEntitlement] = [:]
        for item in list { map["\(item.repo)/\(item.product)"] = item }
        entitlements = map
    }

    private func refreshEntitlements(completion: @escaping (Error?) -> Void) {
        guard accountToken != nil else { completion(nil); return }
        makeClient().fetchEntitlements { [weak self] list, error in
            DispatchQueue.main.async {
                guard let self else { return }
                if let error {
                    completion(self.error(error))
                } else {
                    self.setEntitlements(list ?? [])
                    self.notify()
                    completion(nil)
                }
            }
        }
    }

    // MARK: - Account & device binding

    private func registerDevice(accountToken: String, completion: @escaping (Error?) -> Void) {
        let client = makeClient(accountToken: accountToken)
        client.registerDevice(withID: deviceID, name: UIDevice.current.name) { [weak self] registration, error in
            DispatchQueue.main.async {
                guard let self else { return }
                if let error {
                    completion(self.error(error))
                    return
                }
                if let token = registration?.deviceToken {
                    LegacyKeychain.setString(token, for: self.deviceTokenKey)
                }
                completion(nil)
            }
        }
    }

    func ensureAccount(completion: @escaping (Error?) -> Void) {
        if let token = accountToken {
            if storedDeviceToken == nil {
                registerDevice(accountToken: token, completion: completion)
            } else {
                completion(nil)
            }
            return
        }
        let client = makeClient()
        client.createAccount { [weak self] account, error in
            DispatchQueue.main.async {
                guard let self else { return }
                if let error {
                    completion(self.error(error))
                    return
                }
                guard let account else {
                    completion(LegacyError(message: "The store returned no account."))
                    return
                }
                LegacyKeychain.setString(account.accountID, for: self.accountIDKey)
                LegacyKeychain.setString(account.accountToken, for: self.accountTokenKey)
                LegacyKeychain.setString(account.recoveryKey, for: self.recoveryKeyKey)
                self.registerDevice(accountToken: account.accountToken, completion: completion)
            }
        }
    }

    func recoverAccount(recoveryKey: String, completion: @escaping (Error?) -> Void) {
        let key = recoveryKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else {
            completion(LegacyError(message: "Enter the recovery key shown when the account was created."))
            return
        }
        let client = makeClient(accountToken: nil)
        client.recoverAccount(withRecoveryKey: key) { [weak self] account, error in
            DispatchQueue.main.async {
                guard let self else { return }
                if let error {
                    completion(self.error(error))
                    return
                }
                guard let account else {
                    completion(LegacyError(message: "The store returned no account."))
                    return
                }
                LegacyKeychain.setString(account.accountID, for: self.accountIDKey)
                LegacyKeychain.setString(account.accountToken, for: self.accountTokenKey)
                LegacyKeychain.setString(account.recoveryKey, for: self.recoveryKeyKey)
                LegacyKeychain.setString(nil, for: self.deviceTokenKey)
                self.registerDevice(accountToken: account.accountToken) { error in
                    if let error { completion(error); return }
                    self.refreshEntitlements { _ in completion(nil) }
                }
            }
        }
    }

    // MARK: - Purchase / restore / download

    func purchase(_ product: SydiaProduct, completion: @escaping (Result<LegacyPurchaseOutcome, Error>) -> Void) {
        guard let meta, meta.enabled else {
            completion(.failure(LegacyError(message: "This store is not available right now.")))
            return
        }
        ensureAccount { [weak self] error in
            guard let self else { return }
            if let error { completion(.failure(error)); return }
            let client = self.makeClient()
            client.createOrder(forRepo: product.repo, product: product.name) { order, error in
                DispatchQueue.main.async {
                    if let error { completion(.failure(self.error(error))); return }
                    guard let order else {
                        completion(.failure(LegacyError(message: "The store returned no order.")))
                        return
                    }
                    if meta.simulatedPayments {
                        client.simulatePayment(forOrderID: order.orderID) { entitlement, error in
                            DispatchQueue.main.async {
                                if let error { completion(.failure(self.error(error))); return }
                                if let entitlement { self.setEntitlements(Array(self.entitlements.values) + [entitlement]) }
                                self.refreshEntitlements { refreshError in
                                    if let refreshError { completion(.failure(refreshError)) }
                                    else { completion(.success(.completed)) }
                                }
                            }
                        }
                    } else if meta.checkoutConfigured,
                              let raw = order.checkoutURL,
                              let url = URL(string: raw),
                              url.scheme?.lowercased() == "https" {
                        completion(.success(.checkout(url, orderID: order.orderID)))
                    } else if meta.checkoutConfigured {
                        completion(.failure(LegacyError(message: "The store did not return a valid checkout URL.")))
                    } else {
                        completion(.failure(LegacyError(message: "This store has no checkout provider configured yet.")))
                    }
                }
            }
        }
    }

    /// Poll an order after the hosted checkout sheet closes.
    func checkOrder(orderID: String, attempts: Int = 8, completion: @escaping (Bool) -> Void) {
        guard attempts > 0, accountToken != nil else { completion(false); return }
        let client = makeClient()
        client.fetchOrder(withID: orderID) { [weak self] order, error in
            DispatchQueue.main.async {
                guard let self else { return }
                if error == nil, let order, order.status == .paid {
                    self.refreshEntitlements { _ in completion(true) }
                    return
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                    self.checkOrder(orderID: orderID, attempts: attempts - 1, completion: completion)
                }
            }
        }
    }

    func restorePurchases(completion: @escaping (Result<Int, Error>) -> Void) {
        guard accountToken != nil else {
            completion(.failure(LegacyError(message: "No Sydia account exists on this device yet. Purchase a package or restore an account with its recovery key.")))
            return
        }
        refreshEntitlements { [weak self] error in
            guard let self else { return }
            if let error { completion(.failure(error)) }
            else { completion(.success(self.entitlements.count)) }
        }
    }

    private func downloadOnce(_ product: SydiaProduct, completion: @escaping (Result<Data, Error>) -> Void) {
        let client = makeClient()
        client.downloadPackage(
            forRepo: product.repo,
            name: product.name,
            version: product.version,
            architecture: product.architecture
        ) { data, error in
            DispatchQueue.main.async {
                if let error { completion(.failure(error)) }
                else { completion(.success(data ?? Data())) }
            }
        }
    }

    func download(_ product: SydiaProduct, completion: @escaping (Result<Data, Error>) -> Void) {
        ensureAccount { [weak self] error in
            guard let self else { return }
            if let error { completion(.failure(error)); return }
            self.downloadOnce(product) { result in
                switch result {
                case .success:
                    completion(result)
                case .failure(let error):
                    let ns = error as NSError
                    let text = ns.localizedDescription.lowercased()
                    let canRetry = ns.code == SydiaSDKErrorCode.deviceRequired.rawValue
                        || text.contains("credential") || text.contains("device")
                    guard canRetry, let token = self.accountToken else {
                        completion(.failure(self.error(error)))
                        return
                    }
                    self.registerDevice(accountToken: token) { registerError in
                        if let registerError { completion(.failure(registerError)); return }
                        self.downloadOnce(product) { retryResult in
                            completion(retryResult.mapError { self.error($0) })
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Account devices

extension LegacyCommerce {
    func refreshDevices(completion: ((Error?) -> Void)? = nil) {
        guard accountToken != nil else {
            devices = []
            completion?(nil)
            return
        }
        makeClient().fetchDevices { [weak self] list, error in
            DispatchQueue.main.async {
                guard let self else { return }
                if let error {
                    completion?(self.error(error))
                } else {
                    self.devices = list ?? []
                    self.notify()
                    completion?(nil)
                }
            }
        }
    }

    func removeDevice(id: String, completion: @escaping (Error?) -> Void) {
        makeClient().removeDevice(withID: id) { [weak self] _, error in
            DispatchQueue.main.async {
                guard let self else { return }
                if let error {
                    completion(self.error(error))
                } else {
                    if self.deviceID == id { LegacyKeychain.setString(nil, for: self.deviceTokenKey) }
                    self.refreshDevices { _ in completion(nil) }
                }
            }
        }
    }
}

// MARK: - Paid product → SydiaCore record

extension LegacyCommerce {
    /// Build a `PackageRecord` from store catalog metadata for install/registry.
    static func packageRecord(from product: SydiaProduct, sourceID: UUID?, baseURL: URL?) -> PackageRecord? {
        var fields: [ControlStanza.Field] = [
            .init(name: "Package", value: product.name),
            .init(name: "Version", value: product.version),
            .init(name: "Architecture", value: product.architecture),
            .init(name: "Name", value: product.title),
            .init(name: "Section", value: product.section.isEmpty ? "Uncategorized" : product.section),
            .init(name: "Description", value: product.synopsis),
            .init(name: "SHA256", value: product.sha256 ?? ""),
        ]
        if product.sizeBytes > 0 {
            fields.append(.init(name: "Size", value: String(product.sizeBytes)))
        }
        if let installed = product.installedSizeKiB {
            fields.append(.init(name: "Installed-Size", value: String(installed.intValue)))
        }
        if let depends = product.depends, !depends.isEmpty {
            fields.append(.init(name: "Depends", value: depends))
        }
        return PackageRecord(stanza: ControlStanza(fields: fields), sourceID: sourceID, baseURL: baseURL)
    }
}
