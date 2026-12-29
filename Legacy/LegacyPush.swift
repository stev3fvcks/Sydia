import Foundation
import SydiaSDK
import UIKit
import UserNotifications

extension Notification.Name {
    static let legacyPushChanged = Notification.Name("SydiaLegacy.pushChanged")
}

/// In-house push client for the legacy app: registers with the Sydia push
/// service and long-polls while the app is active. No APNs involved.
final class LegacyPush: NSObject {
    static let shared = LegacyPush()
    static let topics = ["dev.sydia.welcome"]

    private let tokenKey = "legacy.push.token"
    private let enabledKey = "SydiaLegacyPushEnabled"
    private let lastSeqKey = "SydiaLegacyPushLastSeq"

    private var timer: Timer?
    private var isPolling = false
    private(set) var statusMessage = "Push notifications are off."
    private(set) var lastError: String?
    private(set) var lastTitle: String?

    var isEnabled: Bool {
        UserDefaults.standard.bool(forKey: enabledKey) && pushToken != nil
    }

    var pushToken: String? { LegacyKeychain.string(for: tokenKey) }

    private var lastSeq: Int64 {
        get { Int64(UserDefaults.standard.double(forKey: lastSeqKey)) }
        set { UserDefaults.standard.set(Double(newValue), forKey: lastSeqKey) }
    }

    private var baseURL: URL { LegacyCommerce.shared.baseURL }

    private override init() {
        super.init()
        statusMessage = isEnabled ? "Push notifications are on." : "Push notifications are off."
        if isEnabled { lastError = nil }
    }

    private func notify() {
        if Thread.isMainThread {
            NotificationCenter.default.post(name: .legacyPushChanged, object: nil)
        } else {
            DispatchQueue.main.async { [weak self] in self?.notify() }
        }
    }

    private func client(pushToken: String? = nil) -> SydiaPushClient {
        let client = SydiaPushClient(baseURL: baseURL)
        if let token = pushToken { client.updateDeviceToken(token) }
        return client
    }

    // MARK: - Enable / disable

    func setEnabled(_ enabled: Bool, completion: @escaping (Bool, String?) -> Void) {
        if enabled { enable(completion: completion) } else { disable(completion: completion) }
    }

    private func enable(completion: @escaping (Bool, String?) -> Void) {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { [weak self] granted, error in
            DispatchQueue.main.async {
                guard let self else { return }
                guard granted else {
                    self.lastError = error?.localizedDescription ?? "Notifications are disabled for Sydia Legacy in iOS Settings."
                    self.statusMessage = "Push notifications are off."
                    self.notify()
                    completion(false, self.lastError)
                    return
                }
                self.register { ok, message in
                    if ok {
                        self.lastError = nil
                        self.statusMessage = "Subscribed to \(Self.topics.joined(separator: ", "))."
                        UserDefaults.standard.set(true, forKey: self.enabledKey)
                        self.startPolling()
                    }
                    self.notify()
                    completion(ok, message)
                }
            }
        }
    }

    private func register(completion: @escaping (Bool, String?) -> Void) {
        if let existing = pushToken, !existing.isEmpty {
            client(pushToken: existing).updateTopics(Self.topics) { [weak self] topics, error in
                DispatchQueue.main.async {
                    guard let self else { return }
                    if let error {
                        self.lastError = error.localizedDescription
                        completion(false, self.lastError)
                    } else {
                        _ = topics
                        completion(true, nil)
                    }
                }
            }
        } else {
            client().registerDevice(withName: UIDevice.current.name, topics: Self.topics) { [weak self] registration, error in
                DispatchQueue.main.async {
                    guard let self else { return }
                    if let error {
                        self.lastError = error.localizedDescription
                        completion(false, self.lastError)
                        return
                    }
                    guard let registration else {
                        completion(false, "The push service returned no device.")
                        return
                    }
                    LegacyKeychain.setString(registration.pushToken, for: self.tokenKey)
                    completion(true, nil)
                }
            }
        }
    }

    private func disable(completion: @escaping (Bool, String?) -> Void) {
        stopPolling()
        let finish = { [weak self] in
            DispatchQueue.main.async {
                guard let self else { return }
                LegacyKeychain.setString(nil, for: self.tokenKey)
                UserDefaults.standard.set(false, forKey: self.enabledKey)
                self.lastError = nil
                self.statusMessage = "Push notifications are off."
                self.notify()
                completion(true, nil)
            }
        }
        if let token = pushToken, !token.isEmpty {
            client(pushToken: token).unregister { _, _ in finish() }
        } else {
            finish()
        }
    }

    // MARK: - Polling

    func resumeIfNeeded() {
        guard isEnabled else { return }
        startPolling()
    }

    func suspend() {
        timer?.invalidate()
        timer = nil
    }

    private func startPolling() {
        timer?.invalidate()
        poll()
        timer = Timer.scheduledTimer(timeInterval: 20, target: self, selector: #selector(timerFired), userInfo: nil, repeats: true)
    }

    private func stopPolling() {
        timer?.invalidate()
        timer = nil
        isPolling = false
    }

    @objc private func timerFired() {
        poll()
    }

    func poll() {
        guard isEnabled, let token = pushToken, !isPolling else { return }
        isPolling = true
        let after = lastSeq
        client(pushToken: token).poll(after: after, wait: 20) { [weak self] messages, error in
            DispatchQueue.main.async {
                guard let self else { return }
                self.isPolling = false
                if let error {
                    let ns = error as NSError
                    let text = ns.localizedDescription.lowercased()
                    if ns.code == 4 && (text.contains("credential") || text.contains("unauthorized")) {
                        // Push token is unknown to the server: re-register once.
                        LegacyKeychain.setString(nil, for: self.tokenKey)
                        self.register { ok, message in
                            if !ok { self.lastError = message; self.notify() }
                        }
                    } else {
                        self.lastError = error.localizedDescription
                        self.notify()
                    }
                    return
                }
                if let error = self.lastError, error.isEmpty == false {
                    _ = error
                }
                self.lastError = nil
                guard let messages, !messages.isEmpty else { return }
                for message in messages {
                    if message.seq > self.lastSeq { self.lastSeq = message.seq }
                    self.lastTitle = message.title
                    self.deliverLocalNotification(message)
                }
                self.statusMessage = "Latest: \(messages.last?.title ?? "")"
                self.notify()
            }
        }
    }

    private func deliverLocalNotification(_ message: SydiaPushMessage) {
        let content = UNMutableNotificationContent()
        content.title = message.title
        content.body = message.body
        content.sound = .default
        content.userInfo = ["seq": message.seq, "repo": message.repo, "topic": message.topic ?? ""]
        let request = UNNotificationRequest(
            identifier: "sydia-legacy-push-\(message.seq)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request, withCompletionHandler: nil)
    }
}
