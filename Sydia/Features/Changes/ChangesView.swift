import SwiftUI
import SydiaCore

/// Feed of packages added, updated or removed by repositories after Sydia has
/// already seen them once.
struct ChangesView: View {
    @Environment(SydiaStore.self) private var store

    private struct DayGroup: Identifiable {
        let id: String
        let entries: [ChangeLogEntry]
    }

    private var groups: [DayGroup] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: store.changeLog) { entry in
            calendar.startOfDay(for: entry.date)
        }
        return grouped.keys.sorted(by: >).map { day in
            DayGroup(
                id: "\(day.timeIntervalSince1970)",
                entries: grouped[day, default: []].sorted { $0.date > $1.date }
            )
        }
    }

    private func dayTitle(_ id: String) -> String {
        guard let interval = TimeInterval(id) else { return "" }
        let date = Date(timeIntervalSince1970: interval)
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "Today" }
        if calendar.isDateInYesterday(date) { return "Yesterday" }
        return date.formatted(date: .abbreviated, time: .omitted)
    }

    var body: some View {
        Group {
            if store.changeLog.isEmpty {
                ContentUnavailableView(
                    "No Changes Yet",
                    systemImage: "clock.arrow.circlepath",
                    description: Text("After a repository has been refreshed once, new, updated and removed packages are listed here on later refreshes.")
                )
            } else {
                List {
                    ForEach(groups) { group in
                        Section(dayTitle(group.id)) {
                            ForEach(group.entries) { entry in
                                ChangeRow(entry: entry)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Changes")
        .toolbar {
            if !store.changeLog.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Clear", role: .destructive) {
                        store.clearChangeLog()
                    }
                }
            }
        }
    }
}

struct ChangeRow: View {
    @Environment(SydiaStore.self) private var store
    let entry: ChangeLogEntry

    var body: some View {
        if store.record(named: entry.packageName) != nil && entry.kind != .removed {
            NavigationLink(value: AppRoute.package(name: entry.packageName)) {
                content
            }
        } else {
            content
        }
    }

    private var content: some View {
        HStack(alignment: .top, spacing: 10) {
            Text(badgeTitle)
                .font(.caption2.weight(.bold))
                .textCase(.uppercase)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(badgeColor.opacity(0.16), in: Capsule())
                .foregroundStyle(badgeColor)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.packageName)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Text(versionLine)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Text(entry.sourceName)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 2)
    }

    private var badgeTitle: String {
        switch entry.kind {
        case .added: return "New"
        case .updated: return "Update"
        case .removed: return "Removed"
        }
    }

    private var badgeColor: Color {
        switch entry.kind {
        case .added: return .green
        case .updated: return .blue
        case .removed: return .red
        }
    }

    private var versionLine: String {
        switch entry.kind {
        case .added:
            return "Added version \(entry.toVersion ?? "unknown")"
        case .updated:
            return "\(entry.fromVersion ?? "?") → \(entry.toVersion ?? "?")"
        case .removed:
            return "Removed (was \(entry.fromVersion ?? "unknown"))"
        }
    }
}
