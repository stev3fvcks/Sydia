import SwiftUI
import Stev3UI
import SydiaCore

/// Remote package icon with a deterministic monogram fallback in the Sydia
/// brand palette.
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
        .clipShape(RoundedRectangle(cornerRadius: size * 0.26, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                .strokeBorder(Palette.hairline, lineWidth: 1)
        }
        .accessibilityHidden(true)
    }

    private var placeholder: some View {
        ZStack {
            LinearGradient(colors: paletteColors, startPoint: .topLeading, endPoint: .bottomTrailing)
            Text(monogram)
                .font(.system(size: size * 0.42, weight: .heavy, design: .rounded))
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
        [Color(red: 0.36, green: 0.32, blue: 0.92), Color(red: 0.62, green: 0.32, blue: 0.90)],
        [Color(red: 0.25, green: 0.42, blue: 0.90), Color(red: 0.44, green: 0.28, blue: 0.84)],
        [Color(red: 0.58, green: 0.30, blue: 0.88), Color(red: 0.80, green: 0.34, blue: 0.74)],
        [Color(red: 0.30, green: 0.30, blue: 0.82), Color(red: 0.50, green: 0.36, blue: 0.96)],
        [Color(red: 0.46, green: 0.36, blue: 0.96), Color(red: 0.70, green: 0.42, blue: 0.88)],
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
/// base and falls back to a brand-gradient package tile.
struct SourceAvatar: View {
    let source: RepositorySource
    var size: CGFloat = 44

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
        .clipShape(RoundedRectangle(cornerRadius: size * 0.26, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                .strokeBorder(Palette.hairline, lineWidth: 1)
        }
        .accessibilityHidden(true)
    }

    private var fallback: some View {
        ZStack {
            LinearGradient(
                colors: [SydiaBrand.indigo, SydiaBrand.violet],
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
