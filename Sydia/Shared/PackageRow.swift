import SwiftUI
import Stev3UI
import SydiaCore

/// Package card in the stev3ui style: icon, title, synopsis, metadata and an
/// optional trailing chevron.
struct PackageCard: View {
    let record: PackageRecord
    var subtitle: String?
    var showSection = false
    var showsChevron = true

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            PackageIcon(record: record, size: 46)
            VStack(alignment: .leading, spacing: 3) {
                Text(record.title)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.white)
                    .lineLimit(1)
                if !record.synopsis.isEmpty {
                    Text(record.synopsis)
                        .font(.system(size: 12.5, weight: .regular, design: .rounded))
                        .foregroundStyle(Palette.steel)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                if let subtitle {
                    Text(subtitle.uppercased())
                        .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                        .tracking(0.6)
                        .foregroundStyle(Palette.smoke)
                        .lineLimit(1)
                } else if showSection {
                    Text("\(record.sectionName) · v\(record.versionString)".uppercased())
                        .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                        .tracking(0.6)
                        .foregroundStyle(Palette.smoke)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            if showsChevron {
                Stev3Chevron()
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .stev3Panel(cornerRadius: 16)
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// Availability of a dependency alternative relative to installed + catalog.
enum DependencyStatus {
    case installed
    case available
    case missing

    var symbol: String {
        switch self {
        case .installed: return "checkmark.circle.fill"
        case .available: return "arrow.down.circle.fill"
        case .missing: return "xmark.octagon.fill"
        }
    }

    var color: Color {
        switch self {
        case .installed: return Palette.success
        case .available: return SydiaBrand.accent
        case .missing: return Palette.danger
        }
    }
}
