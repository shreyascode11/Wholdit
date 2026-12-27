import Combine
import SwiftUI
import WholditKit

// Everything that newer versions of macOS have, and that macOS 12 and 13 need a stand-in for.
// The simpler look on macOS 12 can be seen on any Mac: see `OlderMac.isPretended`.

@MainActor func announce(_ text: String) {
    if #available(macOS 14, *), !OlderMac.isPretended { return AccessibilityNotification.Announcement(text).post() }
    NSAccessibility.post(element: NSApp.mainWindow ?? NSApp as Any, notification: .announcementRequested, userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
}

@MainActor func comeToFront() {
    if #available(macOS 14, *) { NSApp.activate() } else { NSApp.activate(ignoringOtherApps: true) }
}

extension View {
    @ViewBuilder func underlined(_ isOn: Bool) -> some View {
        if #available(macOS 13, *), !OlderMac.isPretended { underline(isOn) } else { overlay(alignment: .bottom) { Rectangle().frame(height: 1).opacity(isOn ? 1 : 0) } }
    }
    /// `action` gets the new value.
    @ViewBuilder func onNew<Value: Equatable>(_ value: Value, _ action: @escaping (Value) -> Void) -> some View {
        if #available(macOS 14, *), !OlderMac.isPretended { onChange(of: value) { _, new in action(new) } } else { onChange(of: value, perform: action) }
    }
    /// Tells something about the size or place of a view, at first and whenever it changes.
    @ViewBuilder func onGeometry<Value: Equatable & Sendable>(_ read: @escaping @Sendable (GeometryProxy) -> Value, _ action: @escaping (Value) -> Void) -> some View {
        if #available(macOS 13, *), !OlderMac.isPretended {
            onGeometryChange(for: Value.self, of: read, action: action)
        } else {
            background(GeometryReader { room in Color.clear.onAppear { action(read(room)) }.onChange(of: read(room), perform: action) })
        }
    }
    /// Where the pointer is. `nil` when it has left. On macOS 12, Plunk just looks ahead.
    @ViewBuilder func onPointer(_ action: @escaping (CGPoint?) -> Void) -> some View {
        if #available(macOS 13, *) { onContinuousHover { phase in if case .active(let point) = phase { action(point) } else { action(nil) } } } else { self }
    }
    @ViewBuilder func scrollsQuietly(showsBar: Bool) -> some View {
        if #available(macOS 13.3, *), !OlderMac.isPretended { scrollBounceBehavior(.basedOnSize).scrollIndicators(showsBar ? .automatic : .never) } else { self }
    }
    /// Switches in Wholdit's colour. macOS 12 uses the colour from System Preferences.
    @ViewBuilder func switchColor() -> some View {
        if #available(macOS 13, *) { tint(Theme.accent) } else { self }
    }
    @ViewBuilder func menuLooksLikeButton() -> some View {
        if #available(macOS 13, *), !OlderMac.isPretended { menuStyle(.button) } else { menuStyle(.borderlessButton) }
    }
    /// Only the opacity, with an animation of its own.
    @ViewBuilder func fades(to opacity: Double, _ animation: Animation?) -> some View {
        if #available(macOS 14, *), !OlderMac.isPretended { self.animation(animation) { $0.opacity(opacity) } } else { self.opacity(opacity).animation(animation, value: opacity) }
    }
}

/// Centred text with lines of about the same length. macOS 12 breaks the lines where it likes.
struct Balanced<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        if #available(macOS 13, *), !OlderMac.isPretended { BalancedLayout { content } } else { content }
    }
}

/// Side by side, or below each other when the names are long. On macOS 12 a view can't ask how wide another one wants to be, so this measures the names.
struct ButtonPair<Quiet: View, Main: View>: View {
    let names: (quiet: CardAction?, main: CardAction?)
    @ViewBuilder let quiet: Quiet
    @ViewBuilder let main: Main
    var body: some View {
        if #available(macOS 13, *), !OlderMac.isPretended { PairLayout { quiet; main } } else if fits { HStack(spacing: Theme.tight * 2) { quiet.fixedSize(horizontal: names.main != nil, vertical: false); main } } else { VStack(spacing: Theme.tight * 2) { main; quiet } }
    }
    private var fits: Bool {
        guard let quiet = names.quiet, let main = names.main else { return true }
        let left = width(quiet, .regular), right = width(main, .semibold), room = Theme.scene.width - Theme.tight * 2
        return left <= room / 2 && right <= room - left
    }
    private func width(_ button: CardAction, _ weight: NSFont.Weight) -> CGFloat {
        ceil((button.title as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 13, weight: weight)]).width) + Theme.gap * 2 + (button.warns ? 24 : 0)
    }
}

struct FlatTopped: View {
    let top: CGFloat, bottom: CGFloat, fill: AnyShapeStyle
    var body: some View {
        if #available(macOS 13, *), !OlderMac.isPretended {
            UnevenRoundedRectangle(topLeadingRadius: top, bottomLeadingRadius: bottom, bottomTrailingRadius: bottom, topTrailingRadius: top).fill(fill)
        } else { RoundedRectangle(cornerRadius: bottom / 2).fill(fill) }
    }
}

// MARK: The panel, for views deep inside it

private struct PanelKey: EnvironmentKey { static var defaultValue: PanelState? { nil } }
extension EnvironmentValues { var panelState: PanelState? { get { self[PanelKey.self] } set { self[PanelKey.self] = newValue } } }

/// The state of the panel that a view is in, if it is in one. The view is drawn again when it changes.
@MainActor @propertyWrapper struct NearbyPanel: DynamicProperty {
    private final class Relay: ObservableObject {
        private weak var panel: PanelState?
        private var link: AnyCancellable?
        func follow(_ new: PanelState?) {
            guard new !== panel || link == nil else { return }
            panel = new
            link = new?.objectWillChange.sink { [weak self] in self?.objectWillChange.send() }
        }
    }
    @Environment(\.panelState) private var panel
    @StateObject private var relay = Relay()
    var wrappedValue: PanelState? { panel }
    nonisolated func update() { MainActor.assumeIsolated { relay.follow(panel) } }
}

/// A view whose size and edges are decided by its window alone. macOS 13 has settings for this.
class WindowSizedHost<Content: View>: NSHostingView<Content> {
    private var isOld: Bool { if #available(macOS 13.3, *) { OlderMac.isPretended } else { true } }
    required init(rootView: Content) {
        super.init(rootView: rootView)
        if #available(macOS 13, *), !OlderMac.isPretended { sizingOptions = [] }
        if #available(macOS 13.3, *), !OlderMac.isPretended { safeAreaRegions = [] }
    }
    @available(*, unavailable) required init?(coder: NSCoder) { nil }
    override var intrinsicContentSize: NSSize { isOld ? NSSize(width: NSView.noIntrinsicMetric, height: NSView.noIntrinsicMetric) : super.intrinsicContentSize }
    override var safeAreaInsets: NSEdgeInsets { isOld ? NSEdgeInsets() : super.safeAreaInsets }
    override var safeAreaRect: NSRect { isOld ? bounds : super.safeAreaRect }
}
