import SwiftUI
import SydiaCore

/// Standard package list row: icon, title, synopsis and optional metadata.
struct PackageRow: View {
    let record: PackageRecord
    var subtitle: String?
    var showSection = false

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            PackageIcon(record: record)
            VStack(alignment: .leading, spacing: 3) {
                Text(record.title)
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                if !record.synopsis.isEmpty {
                    Text(record.synopsis)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                } else if showSection {
                    Text(record.sectionName)
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 3)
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
        case .installed: return .green
        case .available: return .accentColor
        case .missing: return .red
        }
    }
}
