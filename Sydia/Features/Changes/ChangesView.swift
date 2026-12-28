import SwiftUI
import Stev3UI
import SydiaCore

/// Feed of packages added, updated or removed by repositories after Sydia has
/// already seen them once.
struct ChangesView: View {
    @Environment(SydiaStore.self) private var store
    var onDismiss: (() -> Void)? = nil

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

    private var subtitle: String {
        store.changeLog.isEmpty
            ? "Repository activity"
            : "\(store.changeLog.count) \(store.changeLog.count == 1 ? "change" : "changes") · latest first"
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
        SydiaScreen {
            SydiaRootHeader(title: "Changes", subtitle: subtitle) {
                HStack(spacing: 8) {
                    if !store.changeLog.isEmpty {
                        HeaderTextButton(title: "Clear", tint: Palette.steel, isDestructive: true) {
                            Haptic.tap()
                            store.clearChangeLog()
                        }
                    }
                    if let onDismiss {
                        HeaderTextButton(title: "Done", tint: SydiaBrand.accent) {
                            onDismiss()
                        }
                    }
                }
            }

            if store.changeLog.isEmpty {
                Stev3EmptyState(
                    systemImage: "clock.arrow.circlepath",
                    title: "No Changes Yet",
                    message: "After a repository has been refreshed once, new, updated and removed packages are listed here on later refreshes."
                )
                .padding(.top, 6)
            } else {
                ForEach(groups) { group in
                    VStack(alignment: .leading, spacing: 10) {
                        SectionHeading(dayTitle(group.id), trailing: "\(group.entries.count)")
                        ForEach(group.entries) { entry in
                            ChangeCard(entry: entry)
                        }
                    }
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }
}

struct ChangeCard: View {
    @Environment(SydiaStore.self) private var store
    let entry: ChangeLogEntry

    private var isNavigable: Bool {
        entry.kind != .removed && store.record(named: entry.packageName) != nil
    }

    var body: some View {
        if isNavigable {
            NavigationLink(value: AppRoute.package(name: entry.packageName)) {
                content
            }
            .buttonStyle(.plain)
        } else {
            content
        }
    }

    private var content: some View {
        HStack(alignment: .top, spacing: 10) {
            Stev3Tag(badgeTitle, color: badgeColor)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.packageName)
                    .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(Palette.white)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(versionLine)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(Palette.silver)
                    .lineLimit(1)
                Text(entry.sourceName.uppercased())
                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                    .tracking(0.7)
                    .foregroundStyle(Palette.smoke)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            if isNavigable {
                Stev3Chevron()
                    .padding(.top, 3)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .stev3Panel(cornerRadius: 15)
        .contentShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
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
        case .added: return Palette.success
        case .updated: return SydiaBrand.accent
        case .removed: return Palette.danger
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
