import Foundation
import Observation
import UIKit
import UserNotifications

/// In-house push client for Sydia's official push service (`repo.sydia.dev`).
///
/// No APNs or Apple developer account is involved: the device registers with
/// the server, stores its push token in the Keychain and long-polls
/// `/store/v1/push/messages`. Received notifications are surfaced as local
/// notifications through `UNUserNotificationCenter`.
@MainActor
@Observable
final class PushModel {
    static let defaultBaseURL = URL(string: "https://repo.sydia.dev")!
    static let defaultTopics = ["dev.sydia.welcome"]

    private let baseURL: URL
    private let defaults: UserDefaults
    private let tokenAccount = "push.token"
    private let enabledKey = "sydia.push.enabled"
    private let topicsKey = "sydia.push.topics"
    private let lastSeqKey = "sydia.push.lastSeq"

    private(set) var enabled = false
    private(set) var topics: [String] = PushModel.defaultTopics
    private(set) var lastSeq: Int64 = 0
    private(set) var statusMessage = "Push notifications are off."
    private(set) var lastError: String?
    private(set) var pushToken: String?
    @ObservationIgnored private var pollingTask: Task<Void, Never>?

    init(baseURL: URL = PushModel.defaultBaseURL, defaults: UserDefaults = .standard) {
        self.baseURL = baseURL
        self.defaults = defaults
        self.enabled = defaults.bool(forKey: enabledKey)
        if let stored = defaults.stringArray(forKey: topicsKey), !stored.isEmpty {
            self.topics = stored
        }
        self.lastSeq = Int64(defaults.double(forKey: lastSeqKey))
        self.pushToken = SydiaKeychain.string(for: tokenAccount)
        self.statusMessage = enabled ? "Push notifications are on." : "Push notifications are off."
    }

    /// Restore the subscription after launch and resume long-polling when the
    /// user previously enabled notifications.
    func restore() async {
        guard enabled, let token = pushToken, !token.isEmpty else { return }
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        switch settings.authorizationStatus {
        case .denied:
            enabled = false
            defaults.set(false, forKey: enabledKey)
            lastError = "Notifications are disabled for Sydia in iOS Settings."
            statusMessage = "Push notifications are off."
        case .authorized, .provisional, .ephemeral:
            startPolling()
        default:
            // Not determined yet: wait for the user to enable the toggle.
            break
        }
    }

    /// Enable (requests permission + registers/updates the device) or disable
    /// (unregisters the device token) push notifications.
    func setEnabled(_ value: Bool) async {
        if value {
            await enable()
        } else {
            await disable()
        }
    }

    private func enable() async {
        lastError = nil
        let center = UNUserNotificationCenter.current()
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        guard granted else {
            enabled = false
            defaults.set(false, forKey: enabledKey)
            lastError = "Notifications are disabled for Sydia in iOS Settings."
            statusMessage = "Push notifications are off."
            return
        }
        let service = SydiaPushService(baseURL: baseURL)
        do {
            if let existing = pushToken, !existing.isEmpty {
                let updated = try await service.updateTopics(pushToken: existing, topics: topics)
                topics = updated.isEmpty ? topics : updated
            } else {
                let registration = try await service.register(name: UIDevice.current.name, topics: topics)
                pushToken = registration.pushToken
                SydiaKeychain.setString(registration.pushToken, for: tokenAccount)
                if !registration.topics.isEmpty { topics = registration.topics }
            }
            enabled = true
            defaults.set(true, forKey: enabledKey)
            defaults.set(topics, forKey: topicsKey)
            statusMessage = "Subscribed to \(topics.joined(separator: ", "))."
            startPolling()
        } catch {
            enabled = false
            defaults.set(false, forKey: enabledKey)
            lastError = error.localizedDescription
            statusMessage = "Push notifications are off."
        }
    }

    private func disable() async {
        stopPolling()
        if let token = pushToken, !token.isEmpty {
            try? await SydiaPushService(baseURL: baseURL).unregister(pushToken: token)
        }
        pushToken = nil
        SydiaKeychain.setString(nil, for: tokenAccount)
        enabled = false
        defaults.set(false, forKey: enabledKey)
        lastError = nil
        statusMessage = "Push notifications are off."
    }

    private func startPolling() {
        pollingTask?.cancel()
        pollingTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, self.enabled, let token = self.pushToken, !token.isEmpty else { break }
                do {
                    let messages = try await SydiaPushService(baseURL: self.baseURL)
                        .poll(pushToken: token, after: self.lastSeq, wait: 20)
                    if !messages.isEmpty {
                        await self.handle(messages)
                    }
                    if self.lastError != nil { self.lastError = nil }
                } catch {
                    if Task.isCancelled { break }
                    if let serviceError = error as? StoreServiceError, serviceError.isUnauthorized {
                        // The server no longer knows this push token: register
                        // again with the same topics.
                        await self.reregister()
                        continue
                    }
                    self.lastError = error.localizedDescription
                    try? await Task.sleep(for: .seconds(5))
                }
            }
        }
    }

    private func reregister() async {
        guard enabled else { return }
        if let old = pushToken, !old.isEmpty {
            try? await SydiaPushService(baseURL: baseURL).unregister(pushToken: old)
        }
        pushToken = nil
        SydiaKeychain.setString(nil, for: tokenAccount)
        do {
            let registration = try await SydiaPushService(baseURL: baseURL)
                .register(name: UIDevice.current.name, topics: topics)
            pushToken = registration.pushToken
            SydiaKeychain.setString(registration.pushToken, for: tokenAccount)
            if !registration.topics.isEmpty { topics = registration.topics }
            defaults.set(topics, forKey: topicsKey)
            lastError = nil
            try? await Task.sleep(for: .seconds(1))
        } catch {
            lastError = error.localizedDescription
            try? await Task.sleep(for: .seconds(5))
        }
    }

    private func stopPolling() {
        pollingTask?.cancel()
        pollingTask = nil
    }

    private func handle(_ messages: [PushMessageInfo]) async {
        let center = UNUserNotificationCenter.current()
        for message in messages {
            if message.seq > lastSeq {
                lastSeq = message.seq
            }
            let content = UNMutableNotificationContent()
            content.title = message.title
            content.body = message.body
            content.sound = .default
            var info: [String: Any] = [
                "seq": NSNumber(value: message.seq),
                "repo": message.repo,
            ]
            if let topic = message.topic { info["topic"] = topic }
            content.userInfo = info
            let request = UNNotificationRequest(
                identifier: "sydia-push-\(message.seq)",
                content: content,
                trigger: nil
            )
            try? await center.add(request)
            statusMessage = "Latest: \(message.title)"
        }
        defaults.set(Double(lastSeq), forKey: lastSeqKey)
    }
}
