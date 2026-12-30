import AppKit
import Combine
import SwiftUI
import WholditKit

/// What only the window knows: a drag over it, its size, and what is unfolded in it.
/// What Plunk notices. On its own, so that a moving pointer doesn't draw the whole window again.
@MainActor final class PlunkState: ObservableObject {
    /// Where Plunk looks: at the pointer while it is over the window.
    @Published fileprivate(set) var gaze = CGSize.zero
    @Published fileprivate(set) var opened = 0
    /// The window is open. Plunk rests while it isn't.
    @Published fileprivate(set) var isShown = true
}

@MainActor final class PanelState: ObservableObject {
    let plunk = PlunkState()
    @Published var isOver = false
    var isShown: Bool { get { plunk.isShown } set { plunk.isShown = newValue } }
    @Published var showsSettings = false
    /// The full list of ports, instead of the start screen.
    @Published var showsPorts = false
    /// The list of apps without a window, instead of the start screen.
    @Published var showsHidden = false
    /// Who uses the camera, microphone and screen, instead of the start screen.
    @Published var showsSensors = false
    /// Everything that can be asked for, instead of the start screen.
    @Published var showsProblems = false
    func closePages() { (showsSettings, showsPorts, showsHidden, showsSensors, showsProblems) = (false, false, false, false, false) }
    /// Whether the numbers and paths are unfolded under the card.
    @Published var showsDetails = false
    /// The blocker that the user is asked about before it is forced to quit.
    @Published var forceQuestion: UUID?
    /// The button appears where "Force Quit…" was, so a double-click must not press it.
    @Published private(set) var canConfirmForce = false
    func askAboutForce(_ blocker: Blocker, afterDelay: Bool = true) {
        (canConfirmForce, forceQuestion) = (!afterDelay, blocker.id)
        if afterDelay { Task { try? await Task.sleep(for: .milliseconds(600)); canConfirmForce = true } }
    }
    /// The holder whose command was just copied.
    @Published private(set) var copied: UUID?
    func copy(_ text: String, for holder: UUID) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        copied = holder
        announce(Labels.copied)
        Task { try? await Task.sleep(for: .seconds(2)); if copied == holder { copied = nil } }
    }
    /// How tall the user made the start screen, and cards with a long list. `nil` means as tall as the content.
    @Published var startHeight: CGFloat?
    @Published var cardHeight: CGFloat?
    /// A short card can be dragged taller too, but that ends with the card.
    var shortCardHeight: CGFloat?
    /// A list that scrolls on a card: how tall it is in full, and how tall it is drawn.
    private(set) var list: (full: CGFloat, drawn: CGFloat)?
    static let listHeight: CGFloat = 312 // with half a row at the bottom, which says that there is more
    /// What a taller window adds to that list.
    @Published var listRoom: CGFloat = 0
    /// Everything on the card, with a long list at its normal height.
    var neededHeight: CGFloat { contentHeight - (list.map { $0.drawn - min($0.full, Self.listHeight) } ?? 0) }
    var hasLongList: Bool { (list?.full ?? 0) > Self.listHeight }
    func listChanged(full: CGFloat? = nil, drawn: CGFloat? = nil) {
        list = (full ?? list?.full ?? 0, drawn ?? list?.drawn ?? 0)
        onLayout?()
    }
    func listIsGone() { list = nil; listRoom = 0; onLayout?() }
    /// When a different card came, on the clock that counts since the Mac started.
    private(set) var cardChangedAt: TimeInterval = 0
    func cardChanged(to id: String, isBrief: Bool) {
        cardChangedAt = ProcessInfo.processInfo.systemUptime
        // Checking again leads back to the same card, so the size that the user gave it stays.
        if !isBrief, !wasBrief { shortCardHeight = nil }
        wasBrief = isBrief
        cardID = id
        if let height = heights[id] { contentHeight = height }
        showsDetails = false
        if id != CardInfo.forceID { forceQuestion = nil }
        onLayout?()
    }
    /// The scene grows into the room that a tall window leaves.
    var sceneHeight: CGFloat { Theme.scene.height + min(Theme.scene.height * 0.8, spare * 0.6) }
    /// Height that the window has and the content does not need.
    @Published var spare: CGFloat = 0
    /// The window is too low for its content, and stays that way. While it only grows, no scroll bar should flash.
    @Published var needsScrolling = false
    private var greets = false
    /// How tall the part under the scene wants to be, and who has to know.
    private(set) var contentHeight: CGFloat = 0
    var onLayout: (() -> Void)?
    /// There is a result to see, in case the window had stepped aside.
    var onResult: (() -> Void)?
    /// The app that is about to come forward has something to drag onto this window.
    private var staysUntil: TimeInterval = 0
    func stayInFront(for seconds: TimeInterval = 3) { staysUntil = ProcessInfo.processInfo.systemUptime + seconds }
    var staysInFront: Bool { ProcessInfo.processInfo.systemUptime < staysUntil }

    func greet() { greets = true; plunk.opened += 1 }
    func takeGreeting() -> Bool { defer { greets = false }; return greets }
    /// Every card has a height of its own. While one fades into the next, both report theirs, and a card that comes back
    /// before it has faded out doesn't report again.
    private var heights: [String: CGFloat] = [:]
    private var cardID: String?
    private var wasBrief = false
    func contentChanged(_ height: CGFloat, of id: String) {
        heights[id] = height.rounded(.up)
        if cardID == nil || cardID == id { contentHeight = height.rounded(.up) }
        onLayout?()
    }
    /// `nil` when the pointer has left. Rounded, so that small moves cost nothing.
    func look(at pointer: CGPoint?, width: CGFloat) {
        var new = CGSize.zero
        if let pointer {
            let x = pointer.x - width / 2, y = pointer.y - Theme.topBar - sceneHeight * 0.7, far = max(1, hypot(x, y)), reach = min(1, far / 80)
            new = CGSize(width: (x / far * reach * 8).rounded() / 2, height: (y / far * reach * 5).rounded() / 2)
        }
        if new != plunk.gaze { plunk.gaze = new }
    }
}
