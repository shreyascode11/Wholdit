import AppKit
import SwiftUI
import WholditKit

/// The same as `@State`. In the macOS 27 SDK that name is a macro which only full Xcode can expand,
/// and `scripts/build-app.sh` has to work without it.
typealias ViewState = SwiftUI.State

/// The only place for colours, sizes and spacing. Values come from docs/DESIGN.md.
enum Theme {
    static let accent = contrast(light: 0x0F766E, dark: 0x2DD4BF, strongLight: 0x0B5A54, strongDark: 0x5EEAD4)
    /// For words that can be clicked. Deeper, because glass over something black makes a light window darker.
    static let link = contrast(light: 0x0B5A54, dark: 0x2DD4BF, strongLight: 0x0B5A54, strongDark: 0x5EEAD4)
    static let onAccent = dynamic(light: 0xFFFFFF, dark: 0x06302C)
    static let warning = Color(nsColor: .systemOrange)
    /// Raspberry and wood belong to Plunk alone.
    static let cup = dynamic(light: 0xE11D48, dark: 0xFB7185)
    static let cupShade = dynamic(light: 0xBE123C, dark: 0xE8536C)
    static let cupLight = dynamic(light: 0xFB5C7E, dark: 0xFDA4B4)
    static let blush = dynamic(light: 0xFF8FA6, dark: 0xFFC2CC).opacity(0.75)
    static let wood = dynamic(light: 0xD6A15E, dark: 0xE0B27A)
    static let woodShade = dynamic(light: 0xB07F42, dark: 0xBD8F58)
    static let face = dynamic(light: 0x2A0610, dark: 0x3B0A17)
    /// The Mac, the speaker and the port in the scene, and the tiles on their corner.
    static let thingLight = dynamic(light: 0xF4F5F7, dark: 0xC9CDD3)
    static let thing = dynamic(light: 0xD5D9DE, dark: 0x9CA2AB)
    static let thingShade = dynamic(light: 0xAEB4BC, dark: 0x747A84)
    static let thingDark = dynamic(light: 0x2F3339, dark: 0x202327)
    static let thingText = dynamic(light: 0x2F3339, dark: 0x202327)
    /// The dots that macOS shows in the menu bar.
    static func light(_ sensor: Sensor) -> Color { Color(nsColor: sensor == .camera ? .systemGreen : sensor == .microphone ? .systemOrange : .systemPurple) }
    static let contact = dynamic(light: 0xE3B95B, dark: 0xE3B95B)
    static let screenLight = dynamic(light: 0x8FD6CE, dark: 0x57B8AE)
    static let screen = dynamic(light: 0x3C9A92, dark: 0x1F6F69)
    static let tileDarkLight = dynamic(light: 0x4A4F57, dark: 0x5A606A)
    static let tileDark = dynamic(light: 0x1E2125, dark: 0x30343A)
    static let tileGreyLight = dynamic(light: 0x8D949E, dark: 0x8D949E)
    static let tileGrey = dynamic(light: 0x5F6670, dark: 0x5F6670)
    static let tileTealLight = dynamic(light: 0x23A699, dark: 0x23A699)
    static let tileTeal = dynamic(light: 0x0B6B63, dark: 0x0B6B63)
    static let tileWarmLight = dynamic(light: 0xF0AE4A, dark: 0xF0AE4A)
    static let tileWarm = dynamic(light: 0xC27A12, dark: 0xC27A12)
    /// Lies between the glass of the window and the text, so that nothing behind the window can disturb it.
    static let frost = contrast(veil: (0xFAFBFC, 0.7), dark: (0x1B1D21, 0.66), strong: 0.96)
    static let badge = dynamic(light: 0x2F3339, dark: 0xF4F5F7)
    static let onBadge = dynamic(light: 0xFFFFFF, dark: 0x202327)
    /// For supporting text. The system's own grey is too faint for 4.5:1 on a light panel.
    static let quiet = contrast(light: 0x54585D, dark: 0xB9BDC3, strongLight: 0x2E3236, strongDark: 0xE4E7EB)
    static let subtle = contrast(ink: 0.06, strong: 0.12)
    /// Behind a group of rows, and the line between them.
    static let group = contrast(veil: (0xFFFFFF, 0.62), dark: (0xFFFFFF, 0.07), strong: 0.1)
    static let line = contrast(ink: 0.08, strong: 0.4)
    static let subtleHover = contrast(ink: 0.12, strong: 0.2)

    static let headline = Font.system(size: 17, weight: .bold, design: .rounded)
    static let body = Font.system(size: 13)
    static let bodyStrong = Font.system(size: 13, weight: .semibold)
    static let detail = Font.system(size: 11)
    static let mono = Font.system(size: 11, design: .monospaced)
    static let monoBody = Font.system(size: 13, design: .monospaced)

    /// The cards of the tour look the same in light and in dark mode.
    static let tourTeal = [fixed(0x0F766E), fixed(0x0A4A45)], tourTealGlow = fixed(0x23A699)
    static let tourNight = [fixed(0x202A33), fixed(0x10161B)], tourNightGlow = fixed(0x3E5563)
    static let tourMint = [fixed(0xA9EBDF), fixed(0x74D8C8)], tourMintGlow = fixed(0xE3FBF6)
    static let tourPaper = [fixed(0xFAFBFC), fixed(0xE3EDEB)], tourPaperGlow = fixed(0xFFFFFF)
    static let tourInk = fixed(0x06302C)
    static let tourTitle = Font.system(size: 36, weight: .heavy, design: .rounded)
    static let tourText = Font.system(size: 16)
    static let tourStrong = Font.system(size: 15, weight: .semibold, design: .rounded)
    static let tourCorner: CGFloat = 44

    /// The normal window. People can drag it to any width in the range.
    static let width: CGFloat = 340
    static let widths: ClosedRange<CGFloat> = 320...640
    static let lowestHeight: CGFloat = 320
    static let padding: CGFloat = 16
    static let gap: CGFloat = 12
    static let tight: CGFloat = 4
    static let corner: CGFloat = 8
    static let groupCorner: CGFloat = 14
    static let panelCorner: CGFloat = 24
    static let icon: CGFloat = 32
    static let row: CGFloat = 48
    static let rowIcon: CGFloat = 28
    static let plunk: CGFloat = 79
    static let topBar: CGFloat = 32
    static let scene = CGSize(width: 308, height: 124)
    /// As wide as what is drawn in it, with the raised arms.
    static let sceneNeeds: CGFloat = 228
    static let quick = Animation.easeOut(duration: 0.15)
    static let fade = Animation.easeInOut(duration: 0.2)
    /// How long the window takes to change its height.
    static let resize = 0.32

    private static func fixed(_ hex: Int) -> Color { dynamic(light: hex, dark: hex) }
    private static func dynamic(light: Int, dark: Int) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
        })
    }
}

/// A colour with a stronger version for people who switched on Increase Contrast.
/// SwiftUI doesn't tell an `NSColor` about that setting, so this asks for it.
struct ContrastColors {
    private let light: Color, dark: Color, strongLight: Color, strongDark: Color

    init(light: Int, dark: Int, strongLight: Int, strongDark: Int, alpha: (Double, Double, Double) = (1, 1, 1)) {
        func color(_ hex: Int) -> Color { Color(.sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255) }
        (self.light, self.dark, self.strongLight, self.strongDark) = (color(light).opacity(alpha.0), color(dark).opacity(alpha.1), color(strongLight).opacity(alpha.2), color(strongDark).opacity(alpha.2))
    }
    init(veil light: (Int, Double), dark: (Int, Double), strong: Double) {
        self.init(light: light.0, dark: dark.0, strongLight: light.0, strongDark: dark.0, alpha: (light.1, dark.1, strong))
    }
    /// The colour of text, seen through.
    init(ink alpha: Double, strong: Double) { (light, dark, strongLight, strongDark) = (.black.opacity(alpha), .white.opacity(alpha), .black.opacity(strong), .white.opacity(strong)) }

    func color(isDark: Bool, isStrong: Bool) -> Color { isDark ? isStrong ? strongDark : dark : isStrong ? strongLight : light }

    var style: AnyShapeStyle {
        if #available(macOS 14, *), !OlderMac.isPretended { return AnyShapeStyle(ContrastStyle(colors: self)) }
        return AnyShapeStyle(Color(nsColor: NSColor(name: nil) { appearance in
            NSColor(color(isDark: appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua, isStrong: NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast))
        }))
    }
}

/// Asks for both settings again whenever something is drawn.
@available(macOS 14, *) private struct ContrastStyle: ShapeStyle {
    let colors: ContrastColors
    func resolve(in environment: EnvironmentValues) -> Color { colors.color(isDark: environment.colorScheme == .dark, isStrong: environment.colorSchemeContrast == .increased) }
}
private func contrast(light: Int, dark: Int, strongLight: Int, strongDark: Int) -> AnyShapeStyle { ContrastColors(light: light, dark: dark, strongLight: strongLight, strongDark: strongDark).style }
private func contrast(veil light: (Int, Double), dark: (Int, Double), strong: Double) -> AnyShapeStyle { ContrastColors(veil: light, dark: dark, strong: strong).style }
private func contrast(ink alpha: Double, strong: Double) -> AnyShapeStyle { ContrastColors(ink: alpha, strong: strong).style }

/// Small text or icon buttons that stay in the background until they are needed.
struct QuietButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration) }

    private struct Face: View {
        let configuration: Configuration
        @ViewState private var isHovered = false
        @Environment(\.isFocused) private var isFocused

        var body: some View {
            configuration.label
                .font(Theme.detail)
                .foregroundStyle(isHovered ? AnyShapeStyle(.primary) : AnyShapeStyle(Theme.quiet))
                .frame(minWidth: 24, minHeight: 24)
                .overlay { RoundedRectangle(cornerRadius: Theme.corner).strokeBorder(Theme.accent, lineWidth: 2).padding(.horizontal, -Theme.tight).opacity(isFocused ? 1 : 0) }
                .opacity(configuration.isPressed ? 0.75 : 1)
                .contentShape(.rect)
                .onHover { isHovered = $0 }
        }
    }
}

/// A few words in a sentence that can be clicked.
struct LinkButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration) }

    private struct Face: View {
        let configuration: Configuration
        @ViewState private var isHovered = false
        @Environment(\.isFocused) private var isFocused

        var body: some View {
            configuration.label.font(Theme.bodyStrong).foregroundStyle(Theme.link).underlined(isHovered).opacity(configuration.isPressed ? 0.75 : 1)
                .overlay { RoundedRectangle(cornerRadius: Theme.tight).strokeBorder(Theme.accent, lineWidth: 2).padding(-3).opacity(isFocused ? 1 : 0) }
                .contentShape(.rect.inset(by: -6))
                .onHover { isHovered = $0 }
        }
    }
}

/// A whole row in a group.
struct RowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration) }

    private struct Face: View {
        let configuration: Configuration
        @ViewState private var isHovered = false
        @Environment(\.isFocused) private var isFocused

        var body: some View {
            configuration.label
                .background { Rectangle().fill(Theme.subtle).opacity(isHovered || configuration.isPressed ? 1 : 0).padding(.horizontal, -Theme.gap) }
                .overlay { RoundedRectangle(cornerRadius: Theme.corner).strokeBorder(Theme.accent, lineWidth: 2).padding(.horizontal, -Theme.tight * 2).padding(.vertical, 3).opacity(isFocused ? 1 : 0) }
                .opacity(configuration.isPressed ? 0.75 : 1)
                .contentShape(.rect)
                .onHover { isHovered = $0 }
        }
    }
}

/// Close, Back and the menu, all alike.
struct RoundButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration) }

    private struct Face: View {
        let configuration: Configuration
        @ViewState private var isHovered = false
        @Environment(\.isFocused) private var isFocused

        var body: some View {
            configuration.label
                .font(.system(size: 11, weight: .semibold)).foregroundStyle(isHovered ? AnyShapeStyle(.primary) : AnyShapeStyle(Theme.quiet))
                .frame(width: 22, height: 22)
                .background(isHovered || configuration.isPressed ? Theme.subtleHover : Theme.subtle, in: .circle).gloss(.circle, shadow: 0.08)
                .overlay { Circle().strokeBorder(Theme.accent, lineWidth: 2).padding(-3).opacity(isFocused ? 1 : 0) }
                .opacity(configuration.isPressed ? 0.75 : 1)
                .frame(width: 28, height: 28).contentShape(.rect) // easier to hit than it looks
                .onHover { isHovered = $0 }
        }
    }
}

/// Main and secondary buttons, with hover, pressed, focus and disabled states.
struct PanelButtonStyle: ButtonStyle {
    var isMain = false
    var fills = false
    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration, isMain: isMain, fills: fills) }

    private struct Face: View {
        let configuration: Configuration, isMain: Bool, fills: Bool
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @ViewState private var isHovered = false
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.isFocused) private var isFocused

        var body: some View {
            configuration.label
                .font(isMain ? Theme.bodyStrong : Theme.body)
                .lineLimit(1).truncationMode(.middle)
                .foregroundStyle(isMain ? Theme.onAccent : Color.primary)
                .padding(.horizontal, Theme.gap)
                .frame(maxWidth: fills ? .infinity : nil, minHeight: fills ? 34 : 28)
                .background(isMain ? Theme.accent : isHovered ? Theme.subtleHover : Theme.subtle, in: .capsule)
                .gloss(.capsule, shine: isMain ? 0.75 : 1, shadow: isMain ? 0.2 : 0.08)
                .brightness(isMain && isHovered ? 0.05 : 0)
                .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
                .overlay { Capsule().strokeBorder(Theme.accent, lineWidth: 2).padding(-3).opacity(isFocused ? 1 : 0) }
                .opacity(!isEnabled ? 0.4 : configuration.isPressed ? 0.75 : 1)
                .contentShape(.rect)
                .onHover { isHovered = $0 }
                .animation(Theme.quick, value: isHovered).animation(Theme.quick, value: configuration.isPressed)
        }
    }
}
