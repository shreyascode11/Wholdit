import SwiftUI
import WholditKit

/// The picture on top of every card: what is stuck, what holds it, and Plunk. Decorative: hidden from VoiceOver, and nothing ever waits for it.
/// All positions are from docs/DESIGN.md, inside 308 by 124 points.
struct SceneView: View {
    let spec: SceneSpec
    let mood: Mood
    var panel: PanelState?
    @ObservedObject private var plunk: PlunkState
    var scale: CGFloat = 1
    /// How far someone pulls on Plunk with the mouse, from 0 to 1. `nil` while nobody does. Only in the tour.
    var hand: Double?

    /// Where Plunk stands: the middle of its foot, and how it's turned around that point.
    struct Place: Equatable {
        var foot: CGPoint
        var turn = 0.0
        var isMirrored = false
        /// How far the whole picture is moved, so that what is in it stands in the middle.
        var shift: CGFloat = 0

        init(_ x: CGFloat, _ y: CGFloat, turn: Double = 0, isMirrored: Bool = false) { foot = CGPoint(x: x, y: y); self.turn = turn; self.isMirrored = isMirrored }
        init(_ spec: SceneSpec, _ mood: Mood) {
            switch mood {
            case _ where spec.stuck == nil: self.init(154, 112)
            case .looking, .found: self.init(214, 112, isMirrored: true)
            case .working where spec.holder == nil: self.init(140, 58, turn: 46) // on the stuck thing itself
            case .working: self.init(161, 77, turn: 46)
            case .idle, .eager, .popped, .sorry: self.init(214, 112)
            }
            if spec.stuck != nil { shift = mood == .working ? 6 : -6 }
        }
    }

    @ViewState private var pose: PlunkPose
    @ViewState private var place: Place
    /// What is drawn. The holder stays here for a moment after it let go, so that it can fly off.
    @ViewState private var held: SceneSpec
    /// How far it has flown, from 0 to 1.
    @ViewState private var flight = 0.0
    /// How hard Plunk pulls on it, from 0 to 1.
    @ViewState private var pull = 0.0
    @ViewState private var isTicked: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// For `--snapshots`, which has no time to wait.
    static var standsStill = false
    static let move = Animation.spring(response: 0.45, dampingFraction: 0.72)

    init(spec: SceneSpec, mood: Mood, panel: PanelState? = nil, scale: CGFloat = 1, hand: Double? = nil) {
        self.spec = spec; self.mood = mood; self.panel = panel; plunk = panel?.plunk ?? PlunkState(); self.scale = scale; self.hand = hand
        _pose = ViewState(initialValue: .rest(mood))
        _place = ViewState(initialValue: Place(spec, mood))
        _held = ViewState(initialValue: spec)
        _isTicked = ViewState(initialValue: mood == .popped)
    }

    var body: some View {
        Group {
            if reduceMotion || Self.standsStill {
                // Only fades: every picture is a new one.
                stage(pose: .rest(mood), place: Place(spec, mood), held: spec, flight: 0, pull: 0, isTicked: mood == .popped).id(Act(spec: spec, mood: mood)).transition(.opacity)
            } else {
                stage(pose: pose, place: place, held: held, flight: flight, pull: pull, isTicked: isTicked)
                    .task(id: Act(spec: spec, mood: mood, opened: plunk.opened, isShown: plunk.isShown, isHeld: hand != nil)) { await act() }
                    .onNew(hand) { new in if let new { stretch(new) } }
            }
        }
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : nil, value: Act(spec: spec, mood: mood))
        .frame(width: Theme.scene.width, height: Theme.scene.height)
        .scaleEffect(scale)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private func stage(pose: PlunkPose, place: Place, held: SceneSpec, flight: Double, pull: Double, isTicked: Bool) -> some View {
        ZStack(alignment: .topLeading) {
            if let stuck = held.stuck {
                StuckIcon(stuck: stuck).id(stuck.kind).offset(x: 58, y: 22).transition(.opacity.combined(with: .scale(scale: 0.85, anchor: middle(58, 22, StuckIcon.size))))
            }
            if let holder = held.holder {
                HolderIcon(holder: holder, more: held.more).id(holder)
                    .rotationEffect(.degrees(flight * 50 + pull * 5), anchor: flight > 0 ? .center : .bottomLeading)
                    .scaleEffect(1 - flight * 0.25)
                    .offset(x: 122 + flight * 48 + pull * 2, y: 68 - flight * 92 - pull * 2).opacity(1 - flight)
                    .transition(.opacity.combined(with: .scale(scale: 0.5, anchor: middle(122, 68, HolderIcon.size))))
            }
            PlunkFigure(pose: pose, gaze: mood == .idle ? plunk.gaze : .zero).animation(Theme.quick, value: plunk.gaze)
                .scaleEffect(x: place.isMirrored ? -size : size, y: size, anchor: PlunkGrid.foot)
                .rotationEffect(.degrees(place.turn), anchor: PlunkGrid.foot)
                .offset(x: place.foot.x - PlunkGrid.size.width * PlunkGrid.foot.x, y: place.foot.y - PlunkGrid.size.height * PlunkGrid.foot.y)
            Tick().scaleEffect(isTicked ? 1 : 0.2).opacity(isTicked ? 1 : 0).offset(x: 126, y: 76)
        }
        .frame(width: Theme.scene.width, height: Theme.scene.height, alignment: .topLeading)
        .offset(x: place.shift)
    }
    /// Something that is moved to its place still counts as being in the corner, so its middle is outside of it.
    private func middle(_ x: CGFloat, _ y: CGFloat, _ size: CGFloat) -> UnitPoint { UnitPoint(x: x / size + 0.5, y: y / size + 0.5) }
    private var size: CGFloat { Theme.plunk / PlunkGrid.size.height }

    /// What starts a new act. So does opening the window again. Nothing moves while it is closed.
    private struct Act: Hashable { let spec: SceneSpec, mood: Mood; var opened = 0, isShown = true, isHeld = false }

    private func act() async {
        let rest = PlunkPose.rest(mood), there = Place(spec, mood)
        if mood == .popped { return await pop(rest, there) }
        withAnimation(Self.move) {
            (held, flight, pull, isTicked) = (spec, 0, 0, false)
            place = there
        }
        if hand != nil { return withAnimation(Self.move) { pose = rest } }
        switch mood {
        case .looking:
            // Goes on for as long as the check does, and ends with it.
            var side = 3.0
            while plunk.isShown {
                guard await move(.easeInOut(duration: 0.45), 0.65, { $0 = rest; $0.look.width += side / 2; $0.right.x += side; $0.right.y -= side * 1.5; $0.tilt += side }) else { return }
                side = -side
            }
        case .working:
            guard await move(Self.move, 0.4, { $0 = rest }) else { return }
            while plunk.isShown {
                for _ in 0..<2 {
                    withAnimation(.easeOut(duration: 0.2)) { pull = 0 }
                    guard await move(.easeOut(duration: 0.2), 0.22, { $0 = rest; $0.squash = 0.3 }) else { return }
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) { pull = 1 }
                    guard await move(.spring(response: 0.3, dampingFraction: 0.5), 0.45, { $0.squash = -0.3 }) else { return }
                }
                withAnimation(Self.move) { pull = 0 }
                guard await move(Self.move, 1.6, { $0 = rest }) else { return }
            }
        case .idle:
            guard panel?.takeGreeting() == true else { _ = await move(Self.move, 0, { $0 = rest }); return }
            // One short wave when the window opens, then Plunk stands still.
            guard await move(.spring(response: 0.35, dampingFraction: 0.6), 0.25, { $0 = rest; $0.tilt = -4; $0.right = CGPoint(x: 110, y: 58); $0.laugh = 0.8 }) else { return }
            for x in [103.0, 113] { guard await move(.easeInOut(duration: 0.14), 0.15, { $0.right.x = x }) else { return } }
            guard await move(.spring(response: 0.4, dampingFraction: 0.7), 0.35, { $0 = rest }) else { return }
            guard await move(.easeOut(duration: 0.07), 0.09, { $0.lids = 0 }) else { return }
            _ = await move(.easeOut(duration: 0.1), 0, { $0.lids = 1 })
        case .eager, .found, .sorry, .popped:
            _ = await move(Self.move, 0, { $0 = rest })
        }
    }

    /// Rubber gets longer and thinner the harder it is pulled.
    private func stretch(_ hand: Double) {
        withAnimation(.interactiveSpring(response: 0.18, dampingFraction: 0.7)) {
            pose.squash = -hand * 0.7
            if mood == .working { pull = hand * 2.2 } else { (pose.eyes, pose.brows, pose.laugh, pose.lift) = (1 + hand * 0.25, hand, hand, hand * 5) }
        }
    }

    /// One last squeeze, then the holder flies off, Plunk hops back to the ground, and the tick springs in.
    private func pop(_ rest: PlunkPose, _ there: Place) async {
        held.stuck = spec.stuck
        // Opening the window again must not do it a second time.
        if isTicked { (pose, place) = (rest, there); return }
        guard await move(.easeOut(duration: 0.12), 0.13, { $0.squash = 0.6; $0.strain = 1 }) else { return }
        withAnimation(.easeOut(duration: 0.5)) { flight = 1 }
        withAnimation(Self.move) { place = there; pull = 0 }
        withAnimation(.spring(response: 0.45, dampingFraction: 0.55).delay(0.08)) { isTicked = true }
        guard await move(.spring(response: 0.28, dampingFraction: 0.6), 0.22, { $0 = rest; $0.squash = -0.35; $0.lift = 14; $0.burst = 1 }) else { return }
        guard await move(.spring(response: 0.4, dampingFraction: 0.5), 0.3, { $0 = rest; $0.burst = 0.6 }) else { return }
        _ = await move(.easeOut(duration: 0.3), 0, { $0 = rest })
        (held.holder, flight) = (nil, 0)
    }

    /// `false` when something else happened meanwhile.
    private func move(_ animation: Animation, _ seconds: Double, _ change: (inout PlunkPose) -> Void) async -> Bool {
        withAnimation(animation) { change(&pose) }
        return (try? await Task.sleep(for: .seconds(seconds))) != nil && !Task.isCancelled
    }
}

private extension SceneSpec.Stuck {
    /// The same for a drive before and after it is out, so that its icon stays where it is.
    var kind: String {
        switch self {
        case .drive: "drive"
        case .item(let url): url.path
        case .trash: "trash"
        case .mac, .warmMac, .sensor: "mac"
        case .speaker: "speaker"
        case .key: "key"
        case .wifi: "wifi"
        case .port: "port"
        }
    }
}

/// Only shown after a fix that was checked.
private struct Tick: View {
    var body: some View {
        Circle().fill(Theme.accent).gloss(.circle, shine: 0.8, shadow: 0.2).overlay { Image(systemName: "checkmark").font(.system(size: 17, weight: .bold)).foregroundStyle(Theme.onAccent) }
            .frame(width: 34, height: 34).accessibilityHidden(true)
    }
}
