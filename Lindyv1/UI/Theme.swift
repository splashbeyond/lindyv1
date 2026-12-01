import SwiftUI
import CoreText

// MARK: - Tokens (PRD 4.3). Feature views use these, never raw numbers.

enum Spacing {
    static let xxs: CGFloat = 4
    static let xs: CGFloat = 8
    static let sm: CGFloat = 12
    static let md: CGFloat = 16
    static let lg: CGFloat = 24
    static let xl: CGFloat = 32
    static let xxl: CGFloat = 48
    static let xxxl: CGFloat = 64
    static let huge: CGFloat = 96
}

enum Radius {
    static let sm: CGFloat = 8
    static let md: CGFloat = 14
    static let lg: CGFloat = 20
    static let xl: CGFloat = 28
}

enum Layout {
    static let readingColumn: CGFloat = 640
    static let sideMargin: CGFloat = 24
    static let bottomInset: CGFloat = 160
    static let pillHeight: CGFloat = 56
    static let pillInset: CGFloat = 16
    static let chipHeight: CGFloat = 32
    static let chipPadding: CGFloat = 14
    static let sidebarRow: CGFloat = 44
    static let sidebarIndent: CGFloat = 16
    static let minTarget: CGFloat = 44
    static let sidebarWidthFraction: CGFloat = 0.85
}

// MARK: - Type (PRD 4.2)

enum TypeStyle {
    case display, title, h2, h3, lead, quote
    case body, bodySmall
    case ui, chat, meta, overline, code

    var font: Font {
        switch self {
        case .display:   return .young(34, .largeTitle)
        case .title:     return .young(26, .title)
        case .h2:        return .young(23, .title2)
        case .h3:        return .young(19, .title3)
        case .lead:      return .young(20, .title3)
        case .quote:     return .young(24, .title2)
        case .body:      return .newYork(18, .body)
        case .bodySmall: return .newYork(16, .callout)
        case .ui:        return .system(.subheadline, weight: .medium)
        case .chat:      return .system(.body)
        case .meta:      return .system(.footnote, weight: .medium)
        case .overline:  return .system(.caption, weight: .semibold)
        case .code:      return .system(.body, design: .monospaced)
        }
    }
    var tracking: CGFloat {
        switch self {
        case .display: return -0.4
        case .title: return -0.2
        case .h2, .quote: return -0.1
        case .meta: return 0.2
        case .overline: return 0.6
        default: return 0
        }
    }
    var lineSpacing: CGFloat {
        switch self {
        case .display: return 2
        case .lead: return 6
        case .body: return 6.5
        case .bodySmall: return 4.5
        case .quote: return 6
        default: return 2
        }
    }
    var uppercase: Bool { self == .overline }
}

extension Font {
    static let youngPostScript = "YoungSerif-Regular"

    static func young(_ size: CGFloat, _ style: Font.TextStyle) -> Font {
        .custom(youngPostScript, size: size, relativeTo: style)
    }

    /// New York (system serif) at a fixed design size that still scales with Dynamic Type.
    static func newYork(_ size: CGFloat, _ style: UIFont.TextStyle) -> Font {
        let base = UIFont.systemFont(ofSize: size)
        let descriptor = base.fontDescriptor.withDesign(.serif) ?? base.fontDescriptor
        let font = UIFont(descriptor: descriptor, size: size)
        return Font(UIFontMetrics(forTextStyle: style).scaledFont(for: font))
    }
}

extension View {
    func lindyText(_ style: TypeStyle) -> some View {
        self.font(style.font)
            .tracking(style.tracking)
            .lineSpacing(style.lineSpacing)
            .textCase(style.uppercase ? .uppercase : nil)
    }

    /// Card surface: accent at 8% with a 1 pt accent stroke at 20%. Never nested.
    func lindyCard(_ accent: Color, filled: Bool = true) -> some View {
        self
            .padding(.horizontal, Spacing.lg - Spacing.xxs)
            .padding(.vertical, Spacing.md)
            .background(accent.opacity(filled ? 0.08 : 0), in: .rect(cornerRadius: Radius.lg, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Radius.lg, style: .continuous)
                    .strokeBorder(accent.opacity(0.2), lineWidth: 1)
            )
    }
}

enum FontRegistry {
    /// Package and bundled fonts are not picked up automatically; register at launch.
    static func registerBundledFonts() {
        for ext in ["ttf", "otf"] {
            for url in Bundle.main.urls(forResourcesWithExtension: ext, subdirectory: nil) ?? [] {
                CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            }
        }
    }
}

// MARK: - Color

enum AccentToken: String, CaseIterable, Codable {
    case indigo, blue, teal, green, mint, yellow, orange, red, pink, purple, brown, slate

    var color: Color {
        switch self {
        case .indigo: return Color(red: 0.35, green: 0.34, blue: 0.84)
        case .blue:   return Color(red: 0.0, green: 0.42, blue: 0.9)
        case .teal:   return Color(red: 0.0, green: 0.55, blue: 0.6)
        case .green:  return Color(red: 0.15, green: 0.6, blue: 0.3)
        case .mint:   return Color(red: 0.0, green: 0.6, blue: 0.5)
        case .yellow: return Color(red: 0.72, green: 0.52, blue: 0.0)
        case .orange: return Color(red: 0.9, green: 0.42, blue: 0.05)
        case .red:    return Color(red: 0.84, green: 0.2, blue: 0.22)
        case .pink:   return Color(red: 0.85, green: 0.25, blue: 0.5)
        case .purple: return Color(red: 0.62, green: 0.3, blue: 0.82)
        case .brown:  return Color(red: 0.55, green: 0.4, blue: 0.28)
        case .slate:  return Color(red: 0.36, green: 0.42, blue: 0.5)
        }
    }
}

extension Color {
    static let paper = Color(uiColor: UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 0.07, green: 0.07, blue: 0.07, alpha: 1)
            : UIColor(red: 0.984, green: 0.980, blue: 0.969, alpha: 1)
    })
}

// MARK: - Config (PRD rule 6: one place for tunables)

nonisolated enum AppConfig {
    static let defaultModel = "anthropic/claude-haiku-4.5"
    static let defaultDeepModel = "anthropic/claude-sonnet-4.5"
    static let maxOutputTokens = 4000
    static let recentChatCount = 6
    static let sparksFadeSeconds: Double = 20
    static let pillAutoMinimizeSeconds: Double = 4
    static let streamApplyIntervalMs = 33
    static let sectionHistoryLimit = 5
    static let vaultFolderName = "Lindy"
    static let openRouterURL = URL(string: "https://openrouter.ai/api/v1/chat/completions")!
}

enum SafeArea {
    private static var insets: UIEdgeInsets {
        (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.keyWindow?.safeAreaInsets ?? .zero
    }
    static var top: CGFloat { insets.top }
    static var bottom: CGFloat { insets.bottom }
}
