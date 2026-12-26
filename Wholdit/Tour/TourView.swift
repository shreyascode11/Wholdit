import SwiftUI
import WholditKit

/// Where someone is in the tour, and how hard they pull on Plunk.
@MainActor @Observable final class TourState {
    enum Pull { case held, pulling, free }
    private(set) var step = TourStep.hello
    private(set) var pull = Pull.held
    /// How far Plunk is pulled with the mouse, from 0 to 1. `nil` while nobody does.
    private(set) var hand: Double?
    /// The moment before a card comes off.
    private(set) var isTugging = false
    var topic = TourTopic.sleep
    var practiceFailed = false
    /// The menu bar has no room for the icon.
    var isIconHidden = false

    func go(to new: TourStep?) {
        guard let new else { return }
        if new == .pull { pull = .held }
        (hand, isTugging, step) = (nil, false, new)
    }
    /// Takes the top card off.
    func pullCard() {
        guard !isTugging, let next = step.next else { return }
        isTugging = true
        let from = step
        Task {
            try? await Task.sleep(for: .milliseconds(130))
            if step == from { go(to: next) } else { isTugging = false }
        }
    }
    /// With the button. It takes as long as a real app that closes at once.
    func pullOff() {
        guard step == .pull, pull == .held else { return }
        pull = .pulling
        Task {
            try? await Task.sleep(for: .seconds(1.6))
            if step == .pull, pull == .pulling, hand == nil { pull = .free } // or someone went back
        }
    }

    var canBeGrabbed: Bool { step == .hello || step == .pull && (pull == .held || hand != nil) }
    /// With the mouse. Far enough, and it comes off.
    func drag(_ distance: CGFloat) {
        guard canBeGrabbed else { return }
        if step == .pull { pull = .pulling }
        hand = min(1, max(0, distance / 120))
        guard hand == 1 else { return }
        hand = nil
        if step == .hello { go(to: .pull) } else { pull = .free }
    }
    func letGo() {
        guard hand != nil else { return }
        hand = nil
        if step == .pull { pull = .held }
    }

    /// What the cards say, and VoiceOver too.
    func title(of step: TourStep) -> String {
        switch step {
        case .pull where pull == .free: Labels.tourPulledTitle
        case .ready where isIconHidden: Labels.tourHiddenTitle
        default: step.title
        }
    }
    func text(of step: TourStep) -> String {
        switch step {
        case .pull where pull == .free: Labels.tourPulledText
        case .more: topic.text
        case .ready where practiceFailed: Labels.practiceFailed
        case .ready where isIconHidden: Labels.tourHiddenText
        default: step.text
        }
    }
    #if DEBUG
    init(_ step: TourStep = .hello, pull: Pull = .held, topic: TourTopic = .sleep) { (self.step, self.pull, self.topic) = (step, pull, topic) }
    #endif
}

/// How one card looks. Each has its own colour, so the next ones can be told apart while they are still under it.
private struct TourLook {
    let colors: [Color], glow: Color, isDark: Bool
    init(_ step: TourStep) {
        switch step {
        case .hello, .ready: (colors, glow, isDark) = (Theme.tourTeal, Theme.tourTealGlow, true)
        case .pull: (colors, glow, isDark) = (Theme.tourNight, Theme.tourNightGlow, true)
        case .ways: (colors, glow, isDark) = (Theme.tourMint, Theme.tourMintGlow, false)
        case .more: (colors, glow, isDark) = (Theme.tourPaper, Theme.tourPaperGlow, false)
        }
    }
    var ink: Color { isDark ? .white : Theme.tourInk }
    /// For buttons: the other way round.
    var paper: Color { isDark ? Theme.tourInk : .white }
}

/// A stack of cards that are stuck to each other. The plunger takes them off one by one.
struct TourView: View {
    @Bindable var tour: TourState
    let preferences: Preferences
    /// Only for Plunk: where it looks, and when it waves.
    let panel: PanelState
    var onClose: () -> Void = {}
    var onPractice: () -> Void = {}
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Room for the handle, the shadow, the cards below, and a card that flies off.
    static let margins = EdgeInsets(top: 230, leading: 170, bottom: 90, trailing: 170)
    static let card = CGSize(width: 600, height: 540)
    static var size: CGSize { CGSize(width: card.width + margins.leading + margins.trailing, height: card.height + margins.top + margins.bottom) }

    var body: some View {
        ZStack {
            ForEach(TourStep.allCases, id: \.self) { step in
                // Below 0 it's gone, and above 0 it waits further down.
                let depth = step.rawValue - tour.step.rawValue
                TourPage(step: step, tour: tour, preferences: preferences, panel: panel, isFilled: depth == 0 || depth == -1, onClose: onClose, onPractice: onPractice)
                    .scaleEffect(depth == 0 && tour.isTugging && moves ? 0.97 : 1, anchor: .bottom).animation(.easeOut(duration: 0.13), value: tour.isTugging)
                    .modifier(InStack(depth: depth, moves: moves))
                    .zIndex(-Double(step.rawValue)).allowsHitTesting(depth == 0).disabled(depth != 0).accessibilityHidden(depth != 0)
            }
        }
        .animation(SceneView.standsStill ? nil : moves ? .spring(response: 0.5, dampingFraction: 0.74) : Theme.fade, value: tour.step)
        .padding(Self.margins)
        .onContinuousHover { phase in
            // `look` counts from the top of the normal window, where the scene is.
            if case .active(let p) = phase { panel.look(at: CGPoint(x: p.x, y: p.y - Self.margins.top - 180 + Theme.topBar + panel.sceneHeight * 0.7), width: Self.size.width) } else { panel.look(at: nil, width: Self.size.width) }
        }
        .onChange(of: tour.step) { _, new in
            if new == .ready { panel.greet() }
            AccessibilityNotification.Announcement("\(Labels.tourProgress(new)). \(tour.title(of: new)). \(tour.text(of: new))").post()
        }
        .onChange(of: tour.pull) { _, new in if new == .free { preferences.pop(); AccessibilityNotification.Announcement("\(Labels.tourPulledTitle). \(Labels.tourPulledText)").post() } }
    }
    private var moves: Bool { !reduceMotion && !SceneView.standsStill }
}

private struct InStack: ViewModifier {
    let depth: Int, moves: Bool
    func body(content: Content) -> some View {
        let below = CGFloat(max(0, depth)), isGone = depth < 0
        content
            .scaleEffect(1 - below * 0.05, anchor: .bottom)
            .offset(y: below * 15)
            .rotationEffect(.degrees(isGone && moves ? 10 : 0), anchor: .bottomTrailing)
            .offset(x: isGone && moves ? 60 : 0, y: isGone && moves ? -120 : 0)
            // Solid until it's out of the way, or its words would mix with those of the next card.
            .animation(SceneView.standsStill ? nil : !moves ? Theme.fade : isGone ? .easeIn(duration: 0.16).delay(0.14) : .easeOut(duration: 0.1)) { $0.opacity(isGone || depth > 3 ? 0 : 1) }
    }
}

/// One card.
private struct TourPage: View {
    let step: TourStep
    @Bindable var tour: TourState
    let preferences: Preferences
    let panel: PanelState
    /// Cards that wait below are empty, or Plunk would wave where nobody sees it.
    let isFilled: Bool
    let onClose: () -> Void
    let onPractice: () -> Void

    private var look: TourLook { TourLook(step) }

    var body: some View {
        ZStack { if isFilled { content.transition(.asymmetric(insertion: .identity, removal: .opacity)) } }
            .frame(width: TourView.card.width, height: TourView.card.height)
            .background { TourCard(look: look, sceneHeight: picture.height) }
            .environment(\.colorScheme, look.isDark ? .dark : .light) // whatever mode the Mac is in
    }

    private var content: some View {
        VStack(spacing: 0) {
            scene
            VStack(spacing: Theme.tight * 2) {
                Text(tour.title(of: step)).font(Theme.tourTitle).foregroundStyle(look.ink).accessibilityAddTraits(.isHeader)
                Balanced { Text(tour.text(of: step)).font(Theme.tourText).foregroundStyle(look.ink.opacity(0.92)) }.frame(maxWidth: 440)
            }
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.top, Theme.padding)
            .id("\(tour.pull == .free) \(tour.topic)").transition(.opacity)
            more.padding(.top, Theme.tight * 5)
            Spacer(minLength: 0)
            bar
        }
        .animation(SceneView.standsStill ? nil : Theme.fade, value: tour.pull).animation(SceneView.standsStill ? nil : Theme.fade, value: tour.topic)
        .overlay(alignment: .topTrailing) {
            Button(action: onClose) { Image(systemName: "xmark") }.buttonStyle(RoundButtonStyle()).help(Labels.closeWindow).accessibilityLabel(Labels.closeWindow).padding(Theme.gap)
        }
    }

    private var isPulled: Bool { step == .pull && tour.pull == .free }
    private var isHidden: Bool { step == .ready && tour.isIconHidden }

    // MARK: The picture

    private var scene: some View {
        SceneView(spec: spec, mood: spec.mood, panel: panel, hand: step == tour.step ? tour.hand : nil)
            .scaleEffect(picture.scale, anchor: .bottom)
            .frame(width: TourView.card.width, height: picture.height, alignment: .bottom)
            .overlay { if step == .hello || step == .pull { grip } }
    }
    /// Where Plunk can be grabbed, up to the end of its handle.
    private var grip: some View {
        Color.clear.contentShape(.rect).frame(width: 330).padding(.top, step == .hello ? -44 : 40)
            .offset(x: step == .hello ? 0 : 110)
            .gesture(DragGesture(minimumDistance: 3, coordinateSpace: .global).onChanged { tour.drag(hypot($0.translation.width, $0.translation.height)) }.onEnded { _ in tour.letGo() })
            .onContinuousHover { phase in
                if case .active = phase, tour.canBeGrabbed { (tour.hand == nil ? NSCursor.openHand : .closedHand).set() } else { NSCursor.arrow.set() }
            }
            .accessibilityHidden(true) // the button does the same
    }
    private var picture: (scale: CGFloat, height: CGFloat) {
        switch step {
        case .hello: (3.7, 300)
        case .pull: (2.45, 304)
        case .ways: (1.45, 172)
        case .more: (2.15, 268)
        case .ready: (1.7, 178)
        }
    }
    private var spec: SceneSpec {
        switch step {
        case .hello, .ready: SceneSpec()
        case .pull:
            switch tour.pull {
            case .held: SceneSpec(.drive(nil), holder: Self.preview, mood: .found)
            case .pulling: SceneSpec(.drive(nil), holder: Self.preview, mood: .working)
            case .free: SceneSpec(.drive(nil), mood: .popped)
            }
        case .ways: SceneSpec(.drive(nil), mood: .eager)
        case .more:
            switch tour.topic {
            case .sleep: SceneSpec(.mac, holder: .app("/System/Applications/Photo Booth.app"), mood: .found)
            case .sound: SceneSpec(.speaker, holder: .app("/System/Applications/Music.app"), mood: .found)
            case .file: SceneSpec(.item(Practice.file), holder: .lock, mood: .found)
            case .windows: SceneSpec(.drive(nil), mood: .looking)
            case .port: SceneSpec(.port(3000), holder: .terminal, mood: .found)
            }
        }
    }
    private static let preview = SceneSpec.Holder.app("/System/Applications/Preview.app")

    // MARK: Under the words

    @ViewBuilder private var more: some View {
        switch step {
        case .hello, .pull: EmptyView()
        case .ways:
            VStack(alignment: .leading, spacing: Theme.gap) {
                way(.drop, "tray.and.arrow.down.fill"); way(.finder, "contextualmenu.and.cursorarrow"); way(.nothing, "eject.fill")
            }
        case .more:
            HStack(spacing: Theme.tight * 2) {
                ForEach(TourTopic.allCases, id: \.self) { topic in
                    Button(topic.name) { tour.topic = topic }.buttonStyle(TourPillStyle(look: look, isChosen: tour.topic == topic)).accessibilityAddTraits(tour.topic == topic ? .isSelected : [])
                }
            }
        case .ready:
            VStack(spacing: Theme.gap) {
                if preferences.loginItem != .needsApproval, !isHidden { MenuBarPicture() } // no room for both
                GroupSurface { LoginRows(preferences: preferences) }.background(.black.opacity(0.3), in: .rect(cornerRadius: Theme.groupCorner)).frame(width: 470)
            }
            .font(Theme.body)
        }
    }
    private func way(_ way: TourWay, _ symbol: String) -> some View {
        HStack(spacing: Theme.gap) {
            SymbolTile(symbol: symbol, tint: .dark, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(way.title).font(Theme.tourStrong).foregroundStyle(look.ink)
                Text(way.text).font(Theme.body).foregroundStyle(look.ink.opacity(0.92))
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: The way through

    private var bar: some View {
        HStack(spacing: Theme.tight * 2) {
            if step.before != nil {
                Button { tour.go(to: step.before) } label: { Image(systemName: "chevron.left").offset(x: -0.75) }
                    .buttonStyle(RoundButtonStyle()).keyboardShortcut(.leftArrow, modifiers: []).help(Labels.back).accessibilityLabel(Labels.back)
            }
            Button(step == .ready ? Labels.done : Labels.skip, action: onClose).buttonStyle(TourQuietStyle(look: look))
            Spacer()
            Button(isPulled ? Labels.tourNext : step.button, action: forward).buttonStyle(TourButtonStyle(look: look)).keyboardShortcut(.defaultAction)
                .disabled(step == .pull && tour.pull == .pulling || step == .ready && tour.practiceFailed)
        }
        .padding(.horizontal, Theme.padding * 1.5).padding(.bottom, Theme.padding * 1.5)
        .overlay { Text(Labels.tourProgress(step)).font(Theme.detail).foregroundStyle(.clear).allowsHitTesting(false) } // for VoiceOver: what the stack shows to everyone else
    }
    private func forward() {
        if step == .pull, tour.pull != .free { return tour.pullOff() }
        if step == .ready { return onPractice() }
        tour.pullCard()
    }
}

/// Lighter where Plunk stands. The light ends before the words begin, or they would be hard to read.
private struct TourCard: View {
    let look: TourLook, sceneHeight: CGFloat
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.tourCorner, style: .continuous)
        shape.fill(LinearGradient(colors: look.colors, startPoint: .top, endPoint: .bottom))
            .shadow(color: .black.opacity(0.28), radius: 18, y: 10) // here, or the light would throw one too
            .overlay { look.glow.mask { RadialGradient(colors: [.black, .clear], center: UnitPoint(x: 0.5, y: sceneHeight * 0.55 / TourView.card.height), startRadius: 10, endRadius: sceneHeight * 0.68) }.clipShape(shape) }
            .overlay { shape.strokeBorder(LinearGradient(colors: [.white.opacity(look.isDark ? 0.5 : 0.9), .white.opacity(0.1)], startPoint: .top, endPoint: .bottom), lineWidth: 1) }
            .overlay { MovesWindow().clipShape(shape) }
    }
}

/// Dragging the card moves the window, but dragging Plunk doesn't.
private struct MovesWindow: NSViewRepresentable {
    final class Area: NSView { override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) } }
    func makeNSView(context: Context) -> Area { Area() }
    func updateNSView(_ view: Area, context: Context) {}
}

/// The right end of a menu bar, with Plunk in it.
private struct MenuBarPicture: View {
    var body: some View {
        HStack(spacing: Theme.padding) {
            Image(nsImage: StatusItemController.plunk()).renderingMode(.template).foregroundStyle(Theme.tourInk).padding(.horizontal, Theme.tight * 2).padding(.vertical, 3).background(.white, in: .capsule)
            Image(systemName: "wifi"); Image(systemName: "battery.75percent"); Image(systemName: "magnifyingglass"); Text(verbatim: "9:41")
        }
        .font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.55))
        .padding(.horizontal, Theme.gap).frame(height: 32).background(.black.opacity(0.25), in: .capsule)
        .accessibilityHidden(true)
    }
}

/// The main button, in the strongest contrast to its card.
private struct TourButtonStyle: ButtonStyle {
    let look: TourLook
    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration, look: look) }
    private struct Face: View {
        let configuration: Configuration, look: TourLook
        @ViewState private var isHovered = false
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.isFocused) private var isFocused
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            configuration.label.font(Theme.tourStrong).foregroundStyle(look.paper).lineLimit(1)
                .padding(.horizontal, Theme.padding * 1.5).frame(minHeight: 44)
                .background(look.ink.opacity(isHovered ? 1 : 0.94), in: .capsule)
                .background { Capsule().fill(.black).blur(radius: isHovered ? 8 : 5).offset(y: 3).opacity(isHovered ? 0.3 : 0.2) }
                .overlay { Capsule().strokeBorder(look.ink, lineWidth: 2).padding(-4).opacity(isFocused ? 1 : 0) }
                .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1).opacity(!isEnabled ? 0.45 : configuration.isPressed ? 0.8 : 1)
                .contentShape(.capsule).onHover { isHovered = $0 }
                .animation(Theme.quick, value: isHovered).animation(Theme.quick, value: configuration.isPressed)
        }
    }
}

private struct TourQuietStyle: ButtonStyle {
    let look: TourLook
    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration, look: look) }
    private struct Face: View {
        let configuration: Configuration, look: TourLook
        @ViewState private var isHovered = false
        @Environment(\.isFocused) private var isFocused

        var body: some View {
            configuration.label.font(Theme.tourStrong).foregroundStyle(look.ink.opacity(isHovered ? 1 : 0.85)).underline(isHovered).padding(.horizontal, Theme.tight * 2).frame(minHeight: 44)
                .overlay { Capsule().strokeBorder(look.ink, lineWidth: 2).padding(.vertical, 6).opacity(isFocused ? 1 : 0) }
                .opacity(configuration.isPressed ? 0.75 : 1).contentShape(.rect).onHover { isHovered = $0 }
        }
    }
}

/// One of several things to choose from.
private struct TourPillStyle: ButtonStyle {
    let look: TourLook, isChosen: Bool
    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration, look: look, isChosen: isChosen) }
    private struct Face: View {
        let configuration: Configuration, look: TourLook, isChosen: Bool
        @ViewState private var isHovered = false
        @Environment(\.isFocused) private var isFocused

        var body: some View {
            configuration.label.font(Theme.bodyStrong).foregroundStyle(isChosen ? look.paper : look.ink)
                .padding(.horizontal, Theme.padding).frame(minHeight: 34)
                .background(look.ink.opacity(isChosen ? 0.94 : isHovered ? 0.18 : 0.1), in: .capsule)
                .overlay { Capsule().strokeBorder(look.ink, lineWidth: 2).padding(-3).opacity(isFocused ? 1 : 0) }
                .opacity(configuration.isPressed ? 0.75 : 1).contentShape(.capsule).onHover { isHovered = $0 }
        }
    }
}
