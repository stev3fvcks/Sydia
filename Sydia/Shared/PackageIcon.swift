import SwiftUI
import SydiaCore

/// Remote package icon with a deterministic monogram fallback.
struct PackageIcon: View {
    let record: PackageRecord
    var size: CGFloat = 46

    var body: some View {
        Group {
            if let url = record.icon {
                AsyncImage(url: url) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        placeholder
                    }
                }
            } else {
                placeholder
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                .strokeBorder(.black.opacity(0.06), lineWidth: 0.5)
        }
        .accessibilityHidden(true)
    }

    private var placeholder: some View {
        ZStack {
            LinearGradient(colors: paletteColors, startPoint: .topLeading, endPoint: .bottomTrailing)
            Text(monogram)
                .font(.system(size: size * 0.42, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
    }

    private var monogram: String {
        let base = record.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let letters = base.filter { $0.isLetter || $0.isNumber }
        if let first = letters.first { return String(first).uppercased() }
        return "?"
    }

    private static let palette: [[Color]] = [
        [Color(red: 0.36, green: 0.36, blue: 0.90), Color(red: 0.55, green: 0.30, blue: 0.86)],
        [Color(red: 0.16, green: 0.55, blue: 0.86), Color(red: 0.12, green: 0.36, blue: 0.74)],
        [Color(red: 0.90, green: 0.38, blue: 0.36), Color(red: 0.74, green: 0.22, blue: 0.44)],
        [Color(red: 0.12, green: 0.66, blue: 0.55), Color(red: 0.06, green: 0.45, blue: 0.50)],
        [Color(red: 0.93, green: 0.56, blue: 0.20), Color(red: 0.80, green: 0.33, blue: 0.20)],
    ]

    private var paletteColors: [Color] {
        var hash: UInt64 = 5381
        for scalar in record.name.unicodeScalars {
            hash = (hash &* 33) &+ UInt64(scalar.value)
        }
        return Self.palette[Int(hash % UInt64(Self.palette.count))]
    }
}

/// Repository avatar: tries the Cydia-convention `CydiaIcon.png` at the repo
/// base and falls back to a styled globe tile.
struct SourceAvatar: View {
    let source: RepositorySource
    var size: CGFloat = 40

    var body: some View {
        Group {
            if let url = source.iconURL {
                AsyncImage(url: url) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        fallback
                    }
                }
            } else {
                fallback
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
        .accessibilityHidden(true)
    }

    private var fallback: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.25, green: 0.42, blue: 0.88), Color(red: 0.44, green: 0.29, blue: 0.80)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Image(systemName: "shippingbox.fill")
                .font(.system(size: size * 0.44, weight: .semibold))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
    }
}
