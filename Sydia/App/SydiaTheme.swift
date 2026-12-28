import SwiftUI
import Stev3UI

/// Sydia's brand: the indigo → violet gradient from the app icon, layered on
/// top of stev3ui's monochrome design language.
enum SydiaBrand {
    static let accent = Color(red: 0.50, green: 0.38, blue: 0.98)
    static let accentSecondary = Color(red: 0.66, green: 0.36, blue: 0.95)
    static let indigo = Color(red: 0.36, green: 0.32, blue: 0.92)
    static let violet = Color(red: 0.62, green: 0.32, blue: 0.90)
}

extension Stev3Theme {
    /// Applied once at the root: indigo → violet accent with white ink.
    static let sydia = Stev3Theme.brand(accent: SydiaBrand.accent, secondary: SydiaBrand.accentSecondary)
}

/// The Sydia app icon rendered as a rounded tile; used in root headers.
struct BrandMark: View {
    var size: CGFloat = 42

    var body: some View {
        Image("Brand")
            .resizable()
            .interpolation(.high)
            .scaledToFill()
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.26, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                    .strokeBorder(Palette.hairlineStrong, lineWidth: 1)
            )
            .shadow(color: SydiaBrand.accent.opacity(0.35), radius: 10, y: 4)
            .accessibilityHidden(true)
    }
}

/// Standard scrollable screen: stev3ui ink background, generous gutters and an
/// optional pull-to-refresh.
struct SydiaScreen<Content: View>: View {
    var onRefresh: (@Sendable () async -> Void)?
    private let content: Content

    init(onRefresh: (@Sendable () async -> Void)? = nil, @ViewBuilder content: () -> Content) {
        self.onRefresh = onRefresh
        self.content = content()
    }

    var body: some View {
        ZStack {
            Stev3Background()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    content
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 36)
                .frame(maxWidth: 720)
                .frame(maxWidth: .infinity)
            }
            .modifier(OptionalRefreshModifier(action: onRefresh))
        }
    }
}

private struct OptionalRefreshModifier: ViewModifier {
    let action: (@Sendable () async -> Void)?

    func body(content: Content) -> some View {
        if let action {
            content.refreshable { await action() }
        } else {
            content
        }
    }
}

/// Branded header for tab-root screens (the navigation bar is hidden there).
struct SydiaRootHeader<Trailing: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 12) {
            BrandMark(size: 42)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 24, weight: .heavy, design: .rounded))
                    .foregroundStyle(Palette.white)
                    .lineLimit(1)
                Text(subtitle.uppercased())
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .tracking(0.9)
                    .foregroundStyle(Palette.steel)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 8)
            trailing()
        }
        .padding(.top, 4)
        .padding(.bottom, 2)
    }
}

extension SydiaRootHeader where Trailing == EmptyView {
    init(title: String, subtitle: String) {
        self.title = title
        self.subtitle = subtitle
        self.trailing = { EmptyView() }
    }
}

/// Dark rounded search field in the stev3ui panel language.
struct SydiaSearchField: View {
    @Binding var text: String
    var prompt: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Palette.steel)
            TextField("", text: $text, prompt: Text(prompt).foregroundStyle(Palette.smoke))
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundStyle(Palette.white)
                .tint(SydiaBrand.accent)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Palette.steel)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 44)
        .stev3Panel(cornerRadius: 14)
    }
}

/// Rounded graphite card wrapped around a list of label/value rows separated
/// by hairlines.
struct SydiaInfoPanel<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .stev3Panel()
    }
}

/// Row separator used inside ``SydiaInfoPanel``.
struct PanelDivider: View {
    var body: some View {
        Stev3Divider()
            .padding(.vertical, 9)
    }
}

/// Text-only header action (Clear, Cancel, Done) in the stev3ui micro style.
struct HeaderTextButton: View {
    let title: String
    var tint: Color = SydiaBrand.accent
    var isDestructive = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title.uppercased())
                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                .tracking(1.1)
                .foregroundStyle(isDestructive ? Palette.danger : tint)
                .padding(.horizontal, 11)
                .frame(height: 34)
                .background(Capsule().fill(Palette.graphite.opacity(0.6)))
                .overlay(Capsule().strokeBorder(Palette.hairline, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

/// Small section header used on pushed screens.
struct SectionHeading: View {
    let title: String
    var trailing: String?

    init(_ title: String, trailing: String? = nil) {
        self.title = title
        self.trailing = trailing
    }

    var body: some View {
        Stev3SectionLabel(title, trailing: trailing)
            .padding(.top, 4)
    }
}
