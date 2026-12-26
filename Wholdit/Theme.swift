import AppKit
import SwiftUI

/// The same as `@State`. In the macOS 27 SDK that name is a macro which only full Xcode can expand,
/// and `scripts/build-app.sh` has to work without it.
typealias ViewState = SwiftUI.State

/// The only place for colours, sizes and spacing. Values come from docs/DESIGN.md.
enum Theme {
    static let accent = dynamic(light: 0x0F766E, dark: 0x2DD4BF)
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
    static let contact = dynamic(light: 0xE3B95B, dark: 0xE3B95B)
    static let screenLight = dynamic(light: 0x8FD6CE, dark: 0x57B8AE)
    static let screen = dynamic(light: 0x3C9A92, dark: 0x1F6F69)
    static let tileDark = dynamic(light: 0x24272C, dark: 0x3A3E45)
    static let tileGrey = dynamic(light: 0x6B727C, dark: 0x6B727C)
    static let badge = dynamic(light: 0x2F3339, dark: 0xF4F5F7)
    static let onBadge = dynamic(light: 0xFFFFFF, dark: 0x202327)
    static let window = Color(nsColor: .windowBackgroundColor)
    /// For supporting text. The system's own grey is too faint for 4.5:1 on a light panel.
    static let quiet = Color(nsColor: .labelColor).opacity(0.72)
    static let subtle = Color(nsColor: .labelColor).opacity(0.06)
    /// Behind a group of rows, and the line between them.
    static let group = Color(nsColor: .labelColor).opacity(0.04)
    static let line = Color(nsColor: .labelColor).opacity(0.08)
    static let outline = Color(nsColor: .labelColor).opacity(0.25)
    static let subtleHover = Color(nsColor: .labelColor).opacity(0.12)

    static let headline = Font.system(size: 17, weight: .bold, design: .rounded)
    static let body = Font.system(size: 13)
    static let bodyStrong = Font.system(size: 13, weight: .semibold)
    static let detail = Font.system(size: 11)
    static let mono = Font.system(size: 11, design: .monospaced)
    static let monoBody = Font.system(size: 13, design: .monospaced)

    /// The normal window. People can drag it to any width in the range.
    static let width: CGFloat = 340
    static let widths: ClosedRange<CGFloat> = 320...640
    static let lowestHeight: CGFloat = 320
    static let padding: CGFloat = 16
    static let gap: CGFloat = 12
    static let tight: CGFloat = 4
    static let corner: CGFloat = 8
    static let groupCorner: CGFloat = 10
    static let panelCorner: CGFloat = 16
    static let icon: CGFloat = 32
    static let row: CGFloat = 48
    static let rowIcon: CGFloat = 28
    static let plunk: CGFloat = 79
    static let topBar: CGFloat = 28
    /// Where our own buttons start beside the close button.
    static let afterClose: CGFloat = 34
    static let scene = CGSize(width: 308, height: 124)
    /// As wide as what is drawn in it, with the raised arms.
    static let sceneNeeds: CGFloat = 228
    static let quick = Animation.easeOut(duration: 0.15)

    private static func dynamic(light: Int, dark: Int) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
        })
    }
}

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
            configuration.label.font(Theme.bodyStrong).foregroundStyle(Theme.accent).underline(isHovered).opacity(configuration.isPressed ? 0.75 : 1)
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
                .background { Rectangle().fill(isHovered || configuration.isPressed ? Theme.subtle : .clear).padding(.horizontal, -Theme.gap) }
                .overlay { RoundedRectangle(cornerRadius: Theme.corner).strokeBorder(Theme.accent, lineWidth: 2).padding(.horizontal, -Theme.tight * 2).padding(.vertical, 3).opacity(isFocused ? 1 : 0) }
                .opacity(configuration.isPressed ? 0.75 : 1)
                .contentShape(.rect)
                .onHover { isHovered = $0 }
        }
    }
}

/// Back and the menu, beside the close button.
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
                .background(isHovered || configuration.isPressed ? Theme.subtleHover : Theme.subtle, in: .circle)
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
                .brightness(isMain && isHovered ? 0.05 : 0)
                .overlay { Capsule().strokeBorder(Theme.accent, lineWidth: 2).padding(-3).opacity(isFocused ? 1 : 0) }
                .opacity(!isEnabled ? 0.4 : configuration.isPressed ? 0.75 : 1)
                .contentShape(.rect)
                .onHover { isHovered = $0 }
                .animation(Theme.quick, value: isHovered)
        }
    }
}
