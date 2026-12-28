import Foundation

/// A Debian package version (`[epoch:]upstream[-revision]`).
///
/// Ordering follows the dpkg algorithm: epochs compare numerically, upstream
/// versions and revisions compare with `verrevcmp` (tilde sorts before
/// everything, letters before non-letters, digit runs compare numerically).
public struct DebianVersion: Sendable, Hashable, Codable, Comparable, CustomStringConvertible, LosslessStringConvertible {
    public let epoch: Int
    public let upstream: String
    public let revision: String?
    /// The version exactly as written in the control file.
    public let description: String

    public init?(_ description: String) {
        let trimmed = description.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        guard trimmed.utf8.allSatisfy({ $0 > 0x20 && $0 < 0x7F }) else { return nil }

        var epoch = 0
        var remainder = trimmed[...]

        if let colon = remainder.firstIndex(of: ":") {
            let epochPart = remainder[..<colon]
            guard !epochPart.isEmpty,
                  epochPart.allSatisfy({ $0.isASCII && $0.isNumber }),
                  let value = Int(epochPart)
            else { return nil }
            epoch = value
            remainder = remainder[remainder.index(after: colon)...]
        }

        guard !remainder.isEmpty else { return nil }

        var upstream = String(remainder)
        var revision: String?

        if let dash = remainder.lastIndex(of: "-") {
            let upstreamPart = String(remainder[..<dash])
            let revisionPart = String(remainder[remainder.index(after: dash)...])
            guard !upstreamPart.isEmpty, !revisionPart.isEmpty else { return nil }
            upstream = upstreamPart
            revision = revisionPart
        }

        self.epoch = epoch
        self.upstream = upstream
        self.revision = revision
        self.description = trimmed
    }

    public var isPrerelease: Bool {
        upstream.contains("~") || (revision?.contains("~") ?? false)
    }

    // Equality and hashing follow dpkg version ordering, not spelling:
    // `1.0`, `1.0-0` and `1.00` are the same version (Debian policy: a missing
    // revision is equivalent to revision `0`; digit runs compare numerically).

    public static func == (lhs: DebianVersion, rhs: DebianVersion) -> Bool {
        lhs.epoch == rhs.epoch
            && compare(lhs.upstream, rhs.upstream) == 0
            && compare(lhs.revision ?? "", rhs.revision ?? "") == 0
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(epoch)
        hasher.combine(Self.canonicalBytes(of: upstream))
        hasher.combine(Self.canonicalBytes(of: revision ?? ""))
    }

    public static func < (lhs: DebianVersion, rhs: DebianVersion) -> Bool {
        if lhs.epoch != rhs.epoch { return lhs.epoch < rhs.epoch }
        let upstreamOrder = compare(lhs.upstream, rhs.upstream)
        if upstreamOrder != 0 { return upstreamOrder < 0 }
        return compare(lhs.revision ?? "", rhs.revision ?? "") < 0
    }

    /// A lossy-free encoding of everything `verrevcmp` considers: each
    /// non-digit byte becomes `[byte, 0x00]`, each non-zero digit run becomes
    /// `[0x01, digits..., 0x00]`, and all-zero runs vanish. Two versions compare
    /// equal exactly when their canonical byte sequences are identical.
    static func canonicalBytes(of string: String) -> [UInt8] {
        let bytes = Array(string.utf8)
        var output: [UInt8] = []
        var index = 0
        while index < bytes.count {
            if isDigit(bytes[index]) {
                var end = index
                while end < bytes.count, isDigit(bytes[end]) { end += 1 }
                var start = index
                while start < end, bytes[start] == 48 { start += 1 }
                if start < end {
                    output.append(0x01)
                    output.append(contentsOf: bytes[start..<end])
                    output.append(0x00)
                }
                index = end
            } else {
                output.append(bytes[index])
                output.append(0x00)
                index += 1
            }
        }
        return output
    }

    // MARK: - dpkg verrevcmp

    private static func compare(_ lhs: String, _ rhs: String) -> Int {
        let a = Array(lhs.utf8)
        let b = Array(rhs.utf8)
        var i = 0
        var j = 0

        while i < a.count || j < b.count {
            var firstDigitDifference = 0

            while (i < a.count && !isDigit(a[i])) || (j < b.count && !isDigit(b[j])) {
                let ac = order(i < a.count ? a[i] : 0)
                let bc = order(j < b.count ? b[j] : 0)
                if ac != bc { return ac < bc ? -1 : 1 }
                i += 1
                j += 1
            }

            while i < a.count && a[i] == 48 { i += 1 }
            while j < b.count && b[j] == 48 { j += 1 }

            while i < a.count, j < b.count, isDigit(a[i]), isDigit(b[j]) {
                if firstDigitDifference == 0 {
                    firstDigitDifference = Int(a[i]) - Int(b[j])
                }
                i += 1
                j += 1
            }

            if i < a.count, isDigit(a[i]) { return 1 }
            if j < b.count, isDigit(b[j]) { return -1 }
            if firstDigitDifference != 0 { return firstDigitDifference < 0 ? -1 : 1 }
        }

        return 0
    }

    private static func isDigit(_ byte: UInt8) -> Bool {
        byte >= 48 && byte <= 57
    }

    /// Sort weight of a single byte, matching dpkg's `order()`.
    private static func order(_ byte: UInt8) -> Int {
        if isDigit(byte) { return 0 }
        if (byte >= 65 && byte <= 90) || (byte >= 97 && byte <= 122) { return Int(byte) }
        if byte == 0x7E { return -1 } // '~' sorts before everything, including the empty string
        if byte == 0 { return 0 }
        return Int(byte) + 256
    }
}
