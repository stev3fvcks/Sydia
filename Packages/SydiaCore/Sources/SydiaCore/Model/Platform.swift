import Foundation

/// Static facts about the platform Sydia is running against.
public enum Platform {
    /// Preferred package architecture (rootless, arm64).
    public static let preferredArchitecture = "iphoneos-arm64"
    /// Legacy rootful architecture, used as a fallback.
    public static let legacyArchitectures = ["iphoneos-arm"]
    /// Architectures Sydia accepts from package indexes, in preference order.
    public static let allArchitectures = [preferredArchitecture] + legacyArchitectures
    /// Architecture-independent packages.
    public static let universalArchitecture = "all"

    /// Filename used by Cydia-style repositories for their repository icon.
    public static let repositoryIconName = "CydiaIcon.png"
}

/// Running device context that affects repository access.
public struct ClientProfile: Sendable, Hashable, Codable {
    public var architectures: [String]

    public init(architectures: [String] = Platform.allArchitectures) {
        self.architectures = architectures.isEmpty ? Platform.allArchitectures : architectures
    }

    public static let `default` = ClientProfile()
}
