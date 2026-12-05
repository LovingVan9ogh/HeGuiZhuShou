import SwiftUI
import Observation
import AppKit

/// Default appearance is Dark (user preference: light mode hurts eyes); Light and System remain selectable.
enum AppearanceMode: String, CaseIterable, Identifiable, Codable {
    case dark
    case light
    case system

    var id: String { rawValue }

    var label: String {
        switch self {
        case .dark: return "深色（默认）"
        case .light: return "浅色"
        case .system: return "跟随系统"
        }
    }

    var shortLabel: String {
        switch self {
        case .dark: return "深色"
        case .light: return "浅色"
        case .system: return "系统"
        }
    }

    var iconName: String {
        switch self {
        case .dark: return "moon.fill"
        case .light: return "sun.max.fill"
        case .system: return "circle.lefthalf.filled"
        }
    }
}

@MainActor
@Observable
final class ThemeStore {
    static let appearanceDefaultsKey = "hegui.appearanceMode.v1"

    var appearanceMode: AppearanceMode {
        didSet {
            UserDefaults.standard.set(appearanceMode.rawValue, forKey: Self.appearanceDefaultsKey)
            applyMacAppearance()
        }
    }

    init() {
        UserDefaults.standard.register(defaults: [
            Self.appearanceDefaultsKey: AppearanceMode.dark.rawValue
        ])
        let stored = UserDefaults.standard.string(forKey: Self.appearanceDefaultsKey) ?? AppearanceMode.dark.rawValue
        self.appearanceMode = AppearanceMode(rawValue: stored) ?? .dark
    }

    func applyMacAppearance() {
        switch appearanceMode {
        case .dark:
            NSApp?.appearance = NSAppearance(named: .darkAqua)
        case .light:
            NSApp?.appearance = NSAppearance(named: .aqua)
        case .system:
            NSApp?.appearance = nil
        }
    }
}

/// Apple design-language tokens (source: awesome-design-md/design-md/apple/DESIGN.md).
/// Light: canvas #ffffff / parchment #f5f5f7 / ink #1d1d1f / hairline #e0e0e0 / Action Blue #0066cc.
/// Dark: surface-tile #272729 #2a2a2c #252527 / black #000000 / body-on-dark #ffffff / Sky Link Blue #2997ff.
enum AppRadius {
    static let xs: CGFloat = 5
    static let sm: CGFloat = 8
    static let md: CGFloat = 11
    static let lg: CGFloat = 18
}

/// Appearance-adaptive colors usable outside views that own a `Palette` (sheets, forms).
enum AppColor {
    private static func dynamic(dark: Color, light: Color) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return NSColor(isDark ? dark : light)
        })
    }
    static let primary = Color(hex: 0x0066CC)
    static let primaryFocus = Color(hex: 0x0071E3)
    static let link = dynamic(dark: Color(hex: 0x2997FF), light: Color(hex: 0x0066CC))
    static let ink = dynamic(dark: Color(hex: 0xFFFFFF), light: Color(hex: 0x1D1D1F))
    static let muted = dynamic(dark: Color(hex: 0xCCCCCC).opacity(0.66), light: Color(hex: 0x7A7A7A))
    static let hairline = dynamic(dark: Color(hex: 0xD2D2D7).opacity(0.16), light: Color(hex: 0xE0E0E0))
    static let fillSoft = dynamic(dark: Color(hex: 0xD2D2D7).opacity(0.10), light: Color(hex: 0xF5F5F7))
    static let red = dynamic(dark: Color(hex: 0xFF6961), light: Color(hex: 0xD70015))
    static let green = dynamic(dark: Color(hex: 0x30D158), light: Color(hex: 0x248A3D))
    static let orange = dynamic(dark: Color(hex: 0xFFB340), light: Color(hex: 0xC93400))
    static let windowBg = dynamic(dark: Color(hex: 0x272729), light: Color(hex: 0xFFFFFF))
}

/// Adaptive palette following the Apple design system (dark tiles by default; light canvas/parchment optional).
struct Palette {
    let isDark: Bool

    init(colorScheme: ColorScheme) {
        self.isDark = (colorScheme == .dark)
    }

    // Surfaces: alternate surface instead of adding chrome.
    var windowBg: Color { isDark ? Color(hex: 0x272729) : Color(hex: 0xFFFFFF) }               // surface-tile-1 / canvas
    var toolbarBg: Color { isDark ? Color(hex: 0x000000) : Color(hex: 0xF5F5F7) }              // global-nav black / parchment
    var stripBg: Color { isDark ? Color(hex: 0x252527) : Color(hex: 0xF5F5F7) }                // surface-tile-3 / parchment
    var cardBg: Color { isDark ? Color(hex: 0x2A2A2C) : Color(hex: 0xFFFFFF) }                 // surface-tile-2 / canvas
    var elevatedBg: Color { isDark ? Color(hex: 0xD2D2D7).opacity(0.16) : Color(hex: 0xF5F5F7) } // chip-translucent / parchment
    var tableHeaderBg: Color { isDark ? Color(hex: 0x252527) : Color(hex: 0xF5F5F7) }
    var border: Color { isDark ? Color(hex: 0xD2D2D7).opacity(0.14) : Color(hex: 0xE0E0E0) }   // hairline
    var borderStrong: Color { isDark ? Color(hex: 0xD2D2D7).opacity(0.26) : Color(hex: 0xD2D2D7) }

    // Text
    var ink: Color { isDark ? Color(hex: 0xFFFFFF) : Color(hex: 0x1D1D1F) }
    var inkSecondary: Color { isDark ? Color(hex: 0xCCCCCC) : Color(hex: 0x333333) }
    var inkMuted: Color { isDark ? Color(hex: 0xCCCCCC).opacity(0.66) : Color(hex: 0x7A7A7A) }

    // Single interactive blue
    var accent: Color { isDark ? Color(hex: 0x2997FF) : Color(hex: 0x0066CC) }                  // primary-on-dark / primary
    var accentSolid: Color { Color(hex: 0x0066CC) }                                             // primary (pill fill)
    var accentBg: Color { isDark ? Color(hex: 0x2997FF).opacity(0.14) : Color(hex: 0x0066CC).opacity(0.07) }
    var accentBorder: Color { isDark ? Color(hex: 0x2997FF).opacity(0.38) : Color(hex: 0x0066CC).opacity(0.30) }

    var redText: Color { isDark ? Color(hex: 0xFF8A84) : Color(hex: 0xD70015) }
    var redSolid: Color { Color(hex: 0xD70015) }
    var redBg: Color { isDark ? Color(hex: 0xFF453A).opacity(0.16) : Color(hex: 0xD70015).opacity(0.07) }
    var redRowWash: Color { isDark ? Color(hex: 0xFF453A).opacity(0.11) : Color(hex: 0xD70015).opacity(0.045) }
    var redBorder: Color { isDark ? Color(hex: 0xFF6961).opacity(0.42) : Color(hex: 0xD70015).opacity(0.28) }

    var orangeText: Color { isDark ? Color(hex: 0xFFB340) : Color(hex: 0xC93400) }
    var orangeSolid: Color { isDark ? Color(hex: 0xFF9F0A) : Color(hex: 0xC93400) }
    var orangeBg: Color { isDark ? Color(hex: 0xFF9F0A).opacity(0.16) : Color(hex: 0xC93400).opacity(0.07) }
    var orangeRowWash: Color { isDark ? Color(hex: 0xFF9F0A).opacity(0.09) : Color(hex: 0xC93400).opacity(0.04) }
    var orangeBorder: Color { isDark ? Color(hex: 0xFFB340).opacity(0.38) : Color(hex: 0xC93400).opacity(0.28) }

    var greenText: Color { isDark ? Color(hex: 0x30D158) : Color(hex: 0x248A3D) }
    var greenSolid: Color { Color(hex: 0x248A3D) }
    var greenBg: Color { isDark ? Color(hex: 0x30D158).opacity(0.15) : Color(hex: 0x248A3D).opacity(0.08) }
    var greenBorder: Color { isDark ? Color(hex: 0x30D158).opacity(0.36) : Color(hex: 0x248A3D).opacity(0.30) }

    // Eye-catching distinct color for "套货中" (vivid magenta — kept loud on purpose; unmistakably distinct from red/orange/green/blue)
    var taohuoSolid: Color { isDark ? Color(hex: 0xE23CF2) : Color(hex: 0xC026D3) }
    var taohuoText: Color { isDark ? Color(hex: 0xF8C8FF) : Color(hex: 0xA21CAF) }
    var taohuoBg: Color { isDark ? Color(hex: 0xE23CF2).opacity(0.22) : Color(hex: 0xC026D3).opacity(0.09) }
    var taohuoRowWash: Color { isDark ? Color(hex: 0xE23CF2).opacity(0.13) : Color(hex: 0xC026D3).opacity(0.07) }
    var taohuoBorder: Color { isDark ? Color(hex: 0xEE72FA).opacity(0.70) : Color(hex: 0xC026D3).opacity(0.45) }

    var purpleText: Color { isDark ? Color(hex: 0xBF9BFF) : Color(hex: 0x5E3BC4) }
    var purpleBg: Color { isDark ? Color(hex: 0x8E5CF6).opacity(0.18) : Color(hex: 0x5E3BC4).opacity(0.07) }
    var purpleBorder: Color { isDark ? Color(hex: 0xA78BFA).opacity(0.38) : Color(hex: 0x5E3BC4).opacity(0.28) }

    var tealText: Color { isDark ? Color(hex: 0x40E0D0) : Color(hex: 0x00796B) }
    var tealSolid: Color { Color(hex: 0x00796B) }
    var tealBg: Color { isDark ? Color(hex: 0x40E0D0).opacity(0.14) : Color(hex: 0x00796B).opacity(0.08) }
    var tealBorder: Color { isDark ? Color(hex: 0x40E0D0).opacity(0.35) : Color(hex: 0x00796B).opacity(0.30) }

    var grayPillBg: Color { isDark ? Color(hex: 0xD2D2D7).opacity(0.12) : Color(hex: 0xF5F5F7) }
    var grayPillText: Color { isDark ? Color(hex: 0xCCCCCC) : Color(hex: 0x333333) }
    var grayPillBorder: Color { isDark ? Color(hex: 0xD2D2D7).opacity(0.30) : Color(hex: 0xD2D2D7) }

    var selectedRowBg: Color { isDark ? Color(hex: 0x2997FF).opacity(0.20) : Color(hex: 0x0066CC).opacity(0.08) }
}

// MARK: - Apple button grammars: blue pill CTA, compact utility rect (rounded.sm), pressed = scale transform only

struct ApplePrimaryButtonStyle: ButtonStyle {
    @Environment(\.controlSize) private var controlSize
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let (h, v, size): (CGFloat, CGFloat, CGFloat) = {
            switch controlSize {
            case .mini: return (10, 3, 11)
            case .small: return (14, 5, 12.5)
            default: return (22, 9, 14)
            }
        }()
        configuration.label
            .font(.system(size: size, weight: .regular))
            .tracking(-0.2)
            .foregroundStyle(Color.white)
            .padding(.horizontal, h)
            .padding(.vertical, v)
            .background(Capsule().fill(AppColor.primary))
            .opacity(isEnabled ? 1 : 0.4)
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
    }
}

struct AppleUtilityButtonStyle: ButtonStyle {
    @Environment(\.controlSize) private var controlSize
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var colorScheme

    func makeBody(configuration: Configuration) -> some View {
        let p = Palette(colorScheme: colorScheme)
        let (h, v, size): (CGFloat, CGFloat, CGFloat) = {
            switch controlSize {
            case .mini: return (8, 3, 11)
            case .small: return (12, 5, 12)
            default: return (15, 8, 14)
            }
        }()
        configuration.label
            .font(.system(size: size, weight: .regular))
            .tracking(-0.2)
            .foregroundStyle(p.ink)
            .padding(.horizontal, h)
            .padding(.vertical, v)
            .background(RoundedRectangle(cornerRadius: AppRadius.sm, style: .continuous).fill(p.elevatedBg))
            .opacity(isEnabled ? 1 : 0.4)
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
    }
}

extension ButtonStyle where Self == ApplePrimaryButtonStyle {
    static var applePrimary: ApplePrimaryButtonStyle { ApplePrimaryButtonStyle() }
}

extension ButtonStyle where Self == AppleUtilityButtonStyle {
    static var appleUtility: AppleUtilityButtonStyle { AppleUtilityButtonStyle() }
}

/// Grouped forms inherit the design-system surface instead of the system window material.
struct AppleFormModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let p = Palette(colorScheme: colorScheme)
        content
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background(p.windowBg)
    }
}

/// Sheet root surface (dark tile / canvas) with hairline-only separation — no chrome shadows.
struct AppleSheetSurface: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content.background(Palette(colorScheme: colorScheme).windowBg)
    }
}

extension View {
    func appleForm() -> some View { modifier(AppleFormModifier()) }
    func appleSheetSurface() -> some View { modifier(AppleSheetSurface()) }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}
