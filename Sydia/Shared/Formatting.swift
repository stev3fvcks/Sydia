import Foundation
import SydiaCore

func formattedByteCount(_ bytes: Int?) -> String {
    guard let bytes, bytes > 0 else { return "—" }
    return ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
}

func formattedInstalledSize(kib: Int?) -> String {
    guard let kib, kib > 0 else { return "—" }
    return ByteCountFormatter.string(fromByteCount: Int64(kib) * 1024, countStyle: .file)
}

func appVersionString() -> String {
    let info = Bundle.main.infoDictionary
    let short = info?["CFBundleShortVersionString"] as? String ?? "0.1.0"
    let build = info?["CFBundleVersion"] as? String ?? "1"
    return "\(short) (\(build))"
}

extension PackageRecord {
    /// Short version-and-size line used in package rows.
    var compactSize: String? {
        guard let downloadSize, downloadSize > 0 else { return nil }
        return formattedByteCount(downloadSize)
    }
}
