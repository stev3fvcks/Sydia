import Foundation
@preconcurrency import SydiaSDKSwift

/// Normalized store origin key (scheme://host[:port], no trailing slash) used
/// to scope accounts, Keychain items and cached products.
enum StoreKeys {
    static func originURL(from source: URL) -> URL? {
        guard let components = URLComponents(url: source, resolvingAgainstBaseURL: false),
              let scheme = components.scheme,
              let host = components.host,
              !host.isEmpty
        else { return nil }
        var origin = URLComponents()
        origin.scheme = scheme.lowercased()
        origin.host = host.lowercased()
        origin.port = components.port
        return origin.url
    }

    static func key(for baseURL: URL) -> String {
        var value = baseURL.absoluteString
        while value.hasSuffix("/") { value.removeLast() }
        return value
    }
}

/// A storefront discovered from an enabled repository source.
struct StorefrontSource: Sendable, Hashable, Identifiable {
    let baseURL: URL
    let name: String

    var id: String { StoreKeys.key(for: baseURL) }
}

/// Sendable error surfaced by the service layer.
struct StoreServiceError: LocalizedError, Sendable, Equatable {
    let code: Int
    let message: String

    var errorDescription: String? { message }

    var isDeviceRequired: Bool { code == SydiaSDKErrorCode.deviceRequired.rawValue }
    var isDeviceLimitReached: Bool { code == SydiaSDKErrorCode.deviceLimitReached.rawValue }
    var isEntitlementRequired: Bool { code == SydiaSDKErrorCode.entitlementRequired.rawValue }
    var isUnauthorized: Bool { message.localizedCaseInsensitiveContains("credential") || message.localizedCaseInsensitiveContains("unauthorized") }

    static func wrap(_ error: Error?) -> StoreServiceError {
        guard let error else { return StoreServiceError(code: -1, message: "Unknown store error") }
        let nsError = error as NSError
        return StoreServiceError(code: nsError.code, message: nsError.localizedDescription)
    }
}

struct StoreMeta: Sendable, Equatable {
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

struct AccountCredentialsInfo: Sendable, Equatable {
    let accountID: String
    let accountToken: String
    let recoveryKey: String?
}

struct ProductInfo: Sendable, Hashable, Identifiable {
    let baseURLString: String
    let repo: String
    let name: String
    let priceCents: Int
    let currency: String
    let formattedPrice: String
    let title: String
    let synopsis: String
    let version: String
    let architecture: String
    let section: String
    let sizeBytes: Int64
    let installedSizeKiB: Int?
    let sha256: String?
    let depends: String?
    var storeName: String
    var storeKey: String { StoreKeys.key(for: URL(string: baseURLString) ?? URL(fileURLWithPath: "/")) }
    var entitlementKey: String { "\(repo)/\(name)" }
    var id: String { "\(baseURLString)|\(repo)|\(name)" }

    init(product: SydiaProduct, baseURL: URL, storeName: String) {
        let base = URL(string: product.repo.isEmpty ? baseURL.absoluteString : baseURL.absoluteString) ?? baseURL
        baseURLString = StoreKeys.key(for: base)
        repo = product.repo
        name = product.name
        priceCents = product.priceCents
        currency = product.currency
        formattedPrice = product.formattedPrice
        title = product.title
        synopsis = product.synopsis
        version = product.version
        architecture = product.architecture
        section = product.section
        sizeBytes = product.sizeBytes
        installedSizeKiB = product.installedSizeKiB?.intValue
        sha256 = product.sha256
        depends = product.depends
        self.storeName = storeName
    }
}

struct OrderInfo: Sendable, Equatable {
    let orderID: String
    let status: String
    let amountCents: Int
    let currency: String
    let checkoutURL: String?
    let paymentProvider: String?
    let providerTransactionID: String?

    init(order: SydiaOrder) {
        orderID = order.orderID
        status = order.statusString
        amountCents = order.amountCents
        currency = order.currency
        checkoutURL = order.checkoutURL
        paymentProvider = order.paymentProvider
        providerTransactionID = order.providerTransactionID
    }

    var isPaid: Bool { status == "paid" }
}

struct EntitlementInfo: Sendable, Equatable, Identifiable {
    let accountID: String
    let repo: String
    let product: String
    let orderID: String
    let acquiredAt: String
    let receiptSignature: String
    let receiptPublicKey: String
    /// True when the Ed25519 receipt verifies offline with the store key and
    /// its payload matches the entitlement's account/repo/product/order.
    let receiptVerified: Bool

    var id: String { "\(repo)/\(product)" }
    var entitlementKey: String { "\(repo)/\(product)" }
}

struct DeviceRegistrationInfo: Sendable, Equatable {
    let deviceID: String
    let deviceToken: String
    let name: String?
}

struct AccountDeviceInfo: Sendable, Hashable, Identifiable {
    let deviceID: String
    let accountID: String
    let name: String?
    let createdAt: String
    let lastSeenAt: String

    var id: String { deviceID }
    var displayName: String {
        if let name, !name.isEmpty { return name }
        return "Device \(deviceID.prefix(8))"
    }
}

struct PushRegistrationInfo: Sendable, Equatable {
    let deviceID: String
    let pushToken: String
    let topics: [String]
}

struct PushMessageInfo: Sendable, Equatable, Identifiable {
    let seq: Int64
    let repo: String
    let topic: String?
    let title: String
    let body: String
    let dataDescription: String?

    var id: Int64 { seq }

    init(message: SydiaPushMessage) {
        seq = message.seq
        repo = message.repo
        topic = message.topic
        title = message.title
        body = message.body
        if let data = message.data, JSONSerialization.isValidJSONObject(data),
           let bytes = try? JSONSerialization.data(withJSONObject: data, options: [.sortedKeys]),
           let text = String(data: bytes, encoding: .utf8) {
            dataDescription = text
        } else {
            dataDescription = nil
        }
    }
}

/// Async/Sendable facade over the Objective-C `SydiaSDK` clients.
///
/// Every call creates a short-lived SDK client with the caller's bearer tokens,
/// converts SDK models into Sendable value types inside the completion handler
/// and resumes a continuation. No non-Sendable SDK object crosses an actor
/// boundary.
struct SydiaService: Sendable {
    let baseURL: URL

    private func storeClient(accountToken: String? = nil, deviceToken: String? = nil) -> SydiaStoreClient {
        let client = SydiaStoreClient(baseURL: baseURL)
        if let accountToken { client.updateAccountToken(accountToken) }
        if let deviceToken { client.updateDeviceToken(deviceToken) }
        return client
    }

    private func pushClient(pushToken: String? = nil) -> SydiaPushClient {
        let client = SydiaPushClient(baseURL: baseURL)
        if let pushToken { client.updateDeviceToken(pushToken) }
        return client
    }

    // MARK: Meta & catalog

    func meta() async throws -> StoreMeta {
        let client = storeClient()
        return try await withCheckedThrowingContinuation { continuation in
            client.fetchMeta { dictionary, error in
                if let error {
                    continuation.resume(throwing: StoreServiceError.wrap(error))
                    return
                }
                guard let dictionary else {
                    continuation.resume(throwing: StoreServiceError(code: -1, message: "The store returned no metadata"))
                    return
                }
                continuation.resume(returning: StoreMeta(dictionary: dictionary))
            }
        }
    }

    func products(storeName: String) async throws -> [ProductInfo] {
        let client = storeClient()
        let baseURL = self.baseURL
        return try await withCheckedThrowingContinuation { continuation in
            client.fetchAllProducts { products, error in
                if let error {
                    continuation.resume(throwing: StoreServiceError.wrap(error))
                    return
                }
                let infos = (products ?? []).map { ProductInfo(product: $0, baseURL: baseURL, storeName: storeName) }
                continuation.resume(returning: infos)
            }
        }
    }

    // MARK: Accounts & devices

    func createAccount() async throws -> AccountCredentialsInfo {
        let client = storeClient()
        return try await withCheckedThrowingContinuation { continuation in
            client.createAccount { account, error in
                if let error {
                    continuation.resume(throwing: StoreServiceError.wrap(error))
                    return
                }
                guard let account else {
                    continuation.resume(throwing: StoreServiceError(code: -1, message: "The store returned no account"))
                    return
                }
                continuation.resume(returning: AccountCredentialsInfo(
                    accountID: account.accountID,
                    accountToken: account.accountToken,
                    recoveryKey: account.recoveryKey
                ))
            }
        }
    }

    func recoverAccount(recoveryKey: String) async throws -> AccountCredentialsInfo {
        let client = storeClient()
        return try await withCheckedThrowingContinuation { continuation in
            client.recoverAccount(withRecoveryKey: recoveryKey) { account, error in
                if let error {
                    continuation.resume(throwing: StoreServiceError.wrap(error))
                    return
                }
                guard let account else {
                    continuation.resume(throwing: StoreServiceError(code: -1, message: "The store returned no account"))
                    return
                }
                continuation.resume(returning: AccountCredentialsInfo(
                    accountID: account.accountID,
                    accountToken: account.accountToken,
                    recoveryKey: account.recoveryKey
                ))
            }
        }
    }

    func registerDevice(accountToken: String, deviceID: String, name: String?) async throws -> DeviceRegistrationInfo {
        let client = storeClient(accountToken: accountToken)
        return try await withCheckedThrowingContinuation { continuation in
            client.registerDevice(withID: deviceID, name: name) { registration, error in
                if let error {
                    continuation.resume(throwing: StoreServiceError.wrap(error))
                    return
                }
                guard let registration else {
                    continuation.resume(throwing: StoreServiceError(code: -1, message: "The store returned no device"))
                    return
                }
                continuation.resume(returning: DeviceRegistrationInfo(
                    deviceID: registration.deviceID,
                    deviceToken: registration.deviceToken,
                    name: registration.name
                ))
            }
        }
    }

    func devices(accountToken: String) async throws -> [AccountDeviceInfo] {
        let client = storeClient(accountToken: accountToken)
        return try await withCheckedThrowingContinuation { continuation in
            client.fetchDevices { devices, error in
                if let error {
                    continuation.resume(throwing: StoreServiceError.wrap(error))
                    return
                }
                let infos = (devices ?? []).map {
                    AccountDeviceInfo(
                        deviceID: $0.deviceID,
                        accountID: $0.accountID,
                        name: $0.name,
                        createdAt: $0.createdAt,
                        lastSeenAt: $0.lastSeenAt
                    )
                }
                continuation.resume(returning: infos)
            }
        }
    }

    func removeDevice(accountToken: String, deviceID: String) async throws {
        let client = storeClient(accountToken: accountToken)
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            client.removeDevice(withID: deviceID) { success, error in
                if let error {
                    continuation.resume(throwing: StoreServiceError.wrap(error))
                    return
                }
                if success {
                    continuation.resume(returning: ())
                } else {
                    continuation.resume(throwing: StoreServiceError(code: -1, message: "The device could not be removed"))
                }
            }
        }
    }

    // MARK: Orders, entitlements, downloads

    func createOrder(accountToken: String, repo: String, product: String) async throws -> OrderInfo {
        let client = storeClient(accountToken: accountToken)
        return try await withCheckedThrowingContinuation { continuation in
            client.createOrder(forRepo: repo, product: product) { order, error in
                if let error {
                    continuation.resume(throwing: StoreServiceError.wrap(error))
                    return
                }
                guard let order else {
                    continuation.resume(throwing: StoreServiceError(code: -1, message: "The store returned no order"))
                    return
                }
                continuation.resume(returning: OrderInfo(order: order))
            }
        }
    }

    func order(accountToken: String, orderID: String) async throws -> OrderInfo {
        let client = storeClient(accountToken: accountToken)
        return try await withCheckedThrowingContinuation { continuation in
            client.fetchOrder(withID: orderID) { order, error in
                if let error {
                    continuation.resume(throwing: StoreServiceError.wrap(error))
                    return
                }
                guard let order else {
                    continuation.resume(throwing: StoreServiceError(code: -1, message: "The store returned no order"))
                    return
                }
                continuation.resume(returning: OrderInfo(order: order))
            }
        }
    }

    func simulatePayment(accountToken: String, orderID: String, publicKey: String) async throws -> EntitlementInfo {
        let client = storeClient(accountToken: accountToken)
        return try await withCheckedThrowingContinuation { continuation in
            client.simulatePayment(forOrderID: orderID) { entitlement, error in
                if let error {
                    continuation.resume(throwing: StoreServiceError.wrap(error))
                    return
                }
                guard let entitlement else {
                    continuation.resume(throwing: StoreServiceError(code: -1, message: "The store returned no entitlement"))
                    return
                }
                continuation.resume(returning: Self.entitlementInfo(entitlement, publicKey: publicKey))
            }
        }
    }

    func entitlements(accountToken: String, publicKey: String) async throws -> [EntitlementInfo] {
        let client = storeClient(accountToken: accountToken)
        return try await withCheckedThrowingContinuation { continuation in
            client.fetchEntitlements { entitlements, error in
                if let error {
                    continuation.resume(throwing: StoreServiceError.wrap(error))
                    return
                }
                let infos = (entitlements ?? []).map { Self.entitlementInfo($0, publicKey: publicKey) }
                continuation.resume(returning: infos)
            }
        }
    }

    func download(
        accountToken: String,
        deviceToken: String?,
        repo: String,
        name: String,
        version: String,
        architecture: String
    ) async throws -> Data {
        let client = storeClient(accountToken: accountToken, deviceToken: deviceToken)
        return try await withCheckedThrowingContinuation { continuation in
            client.downloadPackage(forRepo: repo, name: name, version: version, architecture: architecture) { data, error in
                if let error {
                    continuation.resume(throwing: StoreServiceError.wrap(error))
                    return
                }
                continuation.resume(returning: data ?? Data())
            }
        }
    }

    private static func entitlementInfo(_ entitlement: SydiaEntitlement, publicKey: String) -> EntitlementInfo {
        let receipt = entitlement.receipt
        let matches = receipt.accountID == entitlement.accountID
            && receipt.repo == entitlement.repo
            && receipt.product == entitlement.product
            && receipt.orderID == entitlement.orderID
        let verified = matches && !publicKey.isEmpty
            && SydiaSDKSwift.verifyReceipt(receipt, publicKeyBase64: publicKey)
        return EntitlementInfo(
            accountID: entitlement.accountID,
            repo: entitlement.repo,
            product: entitlement.product,
            orderID: entitlement.orderID,
            acquiredAt: "",
            receiptSignature: receipt.signature,
            receiptPublicKey: publicKey,
            receiptVerified: verified
        )
    }
}

/// Push client facade over `SydiaPushClient`.
struct SydiaPushService: Sendable {
    let baseURL: URL

    func register(name: String?, topics: [String]) async throws -> PushRegistrationInfo {
        let client = SydiaPushClient(baseURL: baseURL)
        return try await withCheckedThrowingContinuation { continuation in
            client.registerDevice(withName: name, topics: topics) { registration, error in
                if let error {
                    continuation.resume(throwing: StoreServiceError.wrap(error))
                    return
                }
                guard let registration else {
                    continuation.resume(throwing: StoreServiceError(code: -1, message: "The push service returned no device"))
                    return
                }
                continuation.resume(returning: PushRegistrationInfo(
                    deviceID: registration.deviceID,
                    pushToken: registration.pushToken,
                    topics: registration.topics
                ))
            }
        }
    }

    func updateTopics(pushToken: String, topics: [String]) async throws -> [String] {
        let client = SydiaPushClient(baseURL: baseURL)
        client.updateDeviceToken(pushToken)
        return try await withCheckedThrowingContinuation { continuation in
            client.updateTopics(topics) { updated, error in
                if let error {
                    continuation.resume(throwing: StoreServiceError.wrap(error))
                    return
                }
                continuation.resume(returning: updated ?? topics)
            }
        }
    }

    func unregister(pushToken: String) async throws {
        let client = SydiaPushClient(baseURL: baseURL)
        client.updateDeviceToken(pushToken)
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            client.unregister { success, error in
                if let error {
                    continuation.resume(throwing: StoreServiceError.wrap(error))
                    return
                }
                if success {
                    continuation.resume(returning: ())
                } else {
                    continuation.resume(throwing: StoreServiceError(code: -1, message: "The device could not be unregistered"))
                }
            }
        }
    }

    func poll(pushToken: String, after seq: Int64, wait seconds: TimeInterval) async throws -> [PushMessageInfo] {
        let client = SydiaPushClient(baseURL: baseURL)
        client.updateDeviceToken(pushToken)
        return try await withCheckedThrowingContinuation { continuation in
            client.poll(after: seq, wait: seconds) { messages, error in
                if let error {
                    continuation.resume(throwing: StoreServiceError.wrap(error))
                    return
                }
                continuation.resume(returning: (messages ?? []).map(PushMessageInfo.init(message:)))
            }
        }
    }
}
