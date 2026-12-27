import SwiftUI
import WholditKit

/// A button or a menu item.
@MainActor struct CardAction {
    let title: String
    var warns = false
    var isEnabled = true
    /// Escape does it.
    var cancels = false
    let run: () -> Void

    init(_ title: String, warns: Bool = false, isEnabled: Bool = true, cancels: Bool = false, _ run: @escaping () -> Void) {
        self.title = title; self.warns = warns; self.isEnabled = isEnabled; self.cancels = cancels; self.run = run
    }
}

/// Everything one card shows. Each state of the app fills this in, and `CardView` draws them all the same way.
@MainActor struct CardInfo {
    /// Changes when a different card is shown, not when a number on it changes.
    let id: String
    var scene: SceneSpec
    var headline: String
    /// One new fact. Never repeats the headline.
    var line: String?
    /// Goes on after that line, as a button.
    var link: CardAction?
    /// Under the line instead, when the line is longer than a few words.
    var linkIsBelow = false
    /// News about the last step.
    var note: String?
    var noteWarns = true
    /// A list with its own buttons, under the headline.
    var list: AnyView?
    /// The quieter button on the left, and the main one on the right.
    var quiet: CardAction?
    var main: CardAction?
    /// A way out that appears only when macOS needs very long.
    var late: CardAction?
    var back: (() -> Void)?
    /// Everything else that can be done here.
    var menu: [CardAction] = []
    /// Only shown until an answer comes. The window doesn't shrink for it, or it would shrink and grow at every check.
    var isBrief = false
    /// For Details.
    var processes: [ProcessIdentity] = []
}

/// The part of a card below its scene. Everything is centred.
struct CardView: View {
    let card: CardInfo
    @NearbyPanel private var panel

    var body: some View {
        VStack(spacing: Theme.gap) {
            VStack(spacing: Theme.tight) {
                Balanced { Text(card.headline).font(Theme.headline).accessibilityAddTraits(.isHeader) }
                if let note = card.note { NoteLine(text: note, isWarning: card.noteWarns) }
                if let line = card.line {
                    HStack(alignment: .firstTextBaseline, spacing: Theme.tight) {
                        Balanced { Text(line.withCodeStyle).foregroundStyle(Theme.quiet).monospacedDigit() }
                        if let link = card.link, !card.linkIsBelow { Button(link.title, action: link.run).buttonStyle(LinkButtonStyle()) }
                    }
                    if let link = card.link, card.linkIsBelow { Button(link.title, action: link.run).buttonStyle(LinkButtonStyle()) }
                }
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            if let list = card.list { list.frame(maxWidth: .infinity, alignment: .leading) }
            if card.quiet != nil || card.main != nil {
                ButtonPair(names: (card.quiet, card.main)) { if let quiet = card.quiet { button(quiet, isMain: false) } } main: { if let main = card.main { button(main, isMain: true) } }
                .padding(.top, Theme.tight)
            }
            if let late = card.late { ShowsLate { button(late, isMain: false) } }
            if panel?.showsDetails == true, !card.processes.isEmpty { ProcessList(processes: card.processes) }
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private func button(_ action: CardAction, isMain: Bool) -> some View {
        let button = Button(action: action.run) {
            HStack(spacing: Theme.tight + 2) {
                if action.warns { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.warning).accessibilityHidden(true) }
                Text(action.title)
            }
        }
        .buttonStyle(PanelButtonStyle(isMain: isMain, fills: true)).disabled(!action.isEnabled)
        if isMain { button.keyboardShortcut(.defaultAction) } else if action.cancels { button.keyboardShortcut(.cancelAction) } else { button }
    }
}

/// Centred text with lines of about the same length, instead of a single word on the last one. It takes no more lines than it needs.
@available(macOS 13, *) struct BalancedLayout: Layout {
    func makeCache(subviews: Subviews) -> [CGFloat: CGSize] { [:] }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout [CGFloat: CGSize]) -> CGSize {
        guard let text = subviews.first else { return .zero }
        guard let width = proposal.width, width > 0, width < .infinity else { return text.sizeThatFits(proposal) }
        if let known = cache[width] { return known }
        func size(_ width: CGFloat) -> CGSize { text.sizeThatFits(.init(width: width, height: nil)) }
        var best = size(width)
        if best.height > text.sizeThatFits(.unspecified).height {
            var low = width / 2, high = width
            while high - low > 1 {
                let middle = (low + high) / 2, new = size(middle)
                if new.height <= best.height { (high, best) = (middle, new) } else { low = middle }
            }
        }
        cache[width] = best
        return best
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout [CGFloat: CGSize]) {
        subviews.first?.place(at: bounds.origin, proposal: .init(bounds.size))
    }
}

/// Side by side with the main button on the right and at least as wide, or below each other when a long name needs the room.
@available(macOS 13, *) struct PairLayout: Layout {
    var gap = Theme.tight * 2

    private func widths(_ width: CGFloat, _ views: Subviews) -> (left: CGFloat, right: CGFloat)? {
        guard views.count == 2 else { return nil }
        let left = views[0].sizeThatFits(.unspecified).width, right = views[1].sizeThatFits(.unspecified).width, half = (width - gap) / 2
        return left <= half && right <= width - gap - left ? (left, width - gap - left) : nil
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions(by: CGSize(width: Theme.scene.width, height: 0)).width
        let heights = subviews.map { $0.sizeThatFits(.init(width: width, height: nil)).height }
        return CGSize(width: width, height: widths(width, subviews) != nil ? heights.max() ?? 0 : heights.reduce(0, +) + gap * CGFloat(max(0, subviews.count - 1)))
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        if let (left, right) = widths(bounds.width, subviews) {
            subviews[0].place(at: bounds.origin, proposal: .init(width: left, height: bounds.height))
            subviews[1].place(at: CGPoint(x: bounds.minX + left + gap, y: bounds.minY), proposal: .init(width: right, height: bounds.height))
        } else {
            // The main button comes last in the code, and first on the screen.
            var y = bounds.minY
            for view in subviews.reversed() {
                let height = view.sizeThatFits(.init(width: bounds.width, height: nil)).height
                view.place(at: CGPoint(x: bounds.minX, y: y), proposal: .init(width: bounds.width, height: height))
                y += height + gap
            }
        }
    }
}

/// Close and the way back on the left, and the menu on the right. The red button of macOS would be the only small and coloured one, so it is hidden.
struct TopBar: View {
    let card: CardInfo
    let onClose: () -> Void
    let onSettings: () -> Void
    @NearbyPanel private var panel

    var body: some View {
        HStack(spacing: Theme.tight) {
            Button(action: onClose) { Image(systemName: "xmark") }.buttonStyle(RoundButtonStyle()).help(Labels.closeWindow).accessibilityLabel(Labels.closeWindow)
            if let back = card.back {
                let button = Button(action: back) { Image(systemName: "chevron.left").offset(x: 0.75) }.buttonStyle(RoundButtonStyle()).help(Labels.back).accessibilityLabel(Labels.back)
                // Everywhere else Escape closes the window. Here it means "no, don't force it".
                if card.id == CardInfo.forceID { button.keyboardShortcut(.cancelAction) } else { button }
            }
            Spacer()
            Menu {
                ForEach(Array(card.menu.enumerated()), id: \.offset) { Button($0.element.title, action: $0.element.run).disabled(!$0.element.isEnabled) }
                if !card.processes.isEmpty { Button(panel?.showsDetails == true ? Labels.hideDetails : Labels.showDetails) { panel?.showsDetails.toggle() } }
                if !card.menu.isEmpty || !card.processes.isEmpty { Divider() }
                if card.id != CardInfo.settingsID { Button(Labels.settingsMenu, action: onSettings) }
                Button(Labels.quitWholdit) { NSApp.terminate(nil) }
            } label: { Image(systemName: "ellipsis") }
                .menuLooksLikeButton().menuIndicator(.hidden).buttonStyle(RoundButtonStyle()).fixedSize().help(Labels.more).accessibilityLabel(Labels.more)
        }
        .padding(.horizontal, Theme.tight + 2)
        .frame(height: Theme.topBar)
    }
}

/// News about the last step, under the headline.
struct NoteLine: View {
    let text: String
    var isWarning = true

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.tight + 2) {
            if isWarning { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.warning).accessibilityHidden(true) }
            Balanced { Text(text).foregroundStyle(isWarning ? AnyShapeStyle(.primary) : AnyShapeStyle(Theme.quiet)) }
        }
        .padding(.vertical, Theme.tight)
    }
}

/// For the rare time when macOS needs very long. It stays hidden at first, because most ejects take half a second.
private struct ShowsLate<Content: View>: View {
    @ViewBuilder let content: Content
    @ViewState private var isSlow = false

    var body: some View {
        Group { if isSlow { content.keyboardShortcut(.cancelAction) } }
            .task { try? await Task.sleep(for: .seconds(3)); if !Task.isCancelled { isSlow = true } }
    }
}

/// Secondary buttons in a list, side by side, or below each other when a long name needs the room.
struct RowButtons<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        Group {
            if #available(macOS 13, *), !OlderMac.isPretended {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Theme.tight * 2) { content }
                    VStack(alignment: .leading, spacing: Theme.tight * 2) { content }
                }
            } else { VStack(alignment: .leading, spacing: Theme.tight * 2) { content } }
        }
        .buttonStyle(PanelButtonStyle())
    }
}

/// One of several holders or reasons in a list: its icon, a sentence, and its own buttons.
struct ListRow<Icon: View, Buttons: View>: View {
    let text: String
    var more: String?
    var command: String?
    let hasButtons: Bool
    @ViewBuilder let icon: Icon
    @ViewBuilder let buttons: Buttons

    var body: some View {
        // A single sentence is level with its icon, like the rows on the start screen.
        HStack(alignment: hasButtons || more != nil ? .top : .center, spacing: Theme.gap) {
            icon
            VStack(alignment: .leading, spacing: Theme.tight + 2) {
                Text(text.withCodeStyle)
                if let more { Text(more).foregroundStyle(Theme.quiet) }
                if let command { CommandText(command: command) }
                if hasButtons { RowButtons { buttons } }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, Theme.tight * 2).frame(maxWidth: .infinity, minHeight: Theme.row, alignment: .leading).lined()
        .accessibilityElement(children: .contain).accessibilityLabel(text.replacingOccurrences(of: "`", with: "")) // or nine buttons are all just "Quit Node"
    }
}

/// Something to paste into Terminal.
struct CommandText: View {
    let command: String
    var body: some View {
        Text(command).font(Theme.mono).textSelection(.enabled).padding(.horizontal, Theme.gap).padding(.vertical, Theme.tight * 2)
            .frame(maxWidth: .infinity, alignment: .leading).background(Theme.subtle, in: .rect(cornerRadius: Theme.corner))
    }
}

/// The only place that shows numbers and paths.
private struct ProcessList: View {
    let processes: [ProcessIdentity]

    var body: some View {
        // Chrome alone can have thirty, which would be taller than the screen.
        GroupSurface { if processes.count > 3 { ScrollView { list }.frame(height: 140) } else { list } }
    }
    private var list: some View {
        VStack(alignment: .leading, spacing: Theme.tight) {
            ForEach(processes, id: \.self) { p in
                Text("\(String(p.pid))  \(Sentences.clean(p.executablePath))").font(Theme.mono).textSelection(.enabled).lineLimit(3).truncationMode(.middle)
            }
        }
        .foregroundStyle(Theme.quiet).padding(.vertical, Theme.tight * 2).frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct BlockerIcon: View {
    let blocker: Blocker
    var size = Theme.rowIcon
    var body: some View {
        Group {
            if let path = blocker.bundlePath, blocker.kind == .app {
                Image(nsImage: NSWorkspace.shared.icon(forFile: URL(fileURLWithPath: path).resolvingSymlinksInPath().path)).resizable()
            } else {
                SymbolTile(symbol: blocker.kind == .system ? "gearshape.fill" : "terminal.fill", tint: blocker.kind == .system ? .grey : .dark, size: size)
            }
        }
        .frame(width: size, height: size).accessibilityHidden(true)
    }
}

extension CardInfo {
    static let forceID = "force", settingsID = "settings"
    var brief: CardInfo { var card = self; card.isBrief = true; return card }
    /// While something was asked to quit. The same for every kind of card, because the safety steps are the same:
    /// first only wait, then show its window, and force only as a separate choice that asks again.
    static func waiting(_ blocker: Blocker, _ stage: WaitStage, scene: SceneSpec, text: String, panel: PanelState,
                        onShow: @escaping (ProcessIdentity) -> Void, onStop: @escaping () -> Void, onForce: @escaping () -> Void) -> CardInfo {
        if stage == .canForce, panel.forceQuestion == blocker.id {
            // Waiting is the main button and what Return does. Force quit is never the default.
            return CardInfo(id: forceID, scene: scene, headline: Labels.forceHeadline(blocker), line: Labels.forceWarning,
                            quiet: CardAction(Labels.forceConfirm(blocker), warns: true, isEnabled: panel.canConfirmForce, onForce),
                            main: CardAction(Labels.keepWaiting) { panel.forceQuestion = nil }, back: { panel.forceQuestion = nil })
        }
        var card = CardInfo(id: "waiting-\(stage)", scene: scene, headline: Labels.waitingHeadline(blocker), line: text, back: onStop)
        let stop = CardAction(Labels.stopWaiting, onStop)
        let show = blocker.canBeShown ? blocker.quitTarget.map { app in CardAction(Labels.show(blocker.displayName)) { onShow(app) } } : nil
        switch stage {
        case .asked: card.quiet = stop
        case .mayBeSaving: (card.quiet, card.main) = (stop, show)
        case .canForce:
            card.quiet = CardAction(Labels.forceQuit) { panel.askAboutForce(blocker) }
            card.main = show ?? stop
            if show != nil { card.menu = [stop] }
        }
        return card
    }
}

extension String {
    /// Shows `file names` in code style, while the file name itself can't add links or bold text.
    var withCodeStyle: AttributedString {
        var out = AttributedString()
        for (i, part) in split(separator: "`", omittingEmptySubsequences: false).enumerated() {
            var piece = AttributedString(String(part))
            if i % 2 == 1 { piece.font = .system(size: 12, design: .monospaced) }
            out += piece
        }
        return out
    }
}
