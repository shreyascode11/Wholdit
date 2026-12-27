import SwiftUI
import WholditKit

/// Rows on a quiet background.
struct GroupSurface<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }.padding(.top, -1)
            .padding(.horizontal, Theme.gap)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.group, in: .rect(cornerRadius: Theme.groupCorner))
            .clipShape(.rect(cornerRadius: Theme.groupCorner))
            .overlay { RoundedRectangle(cornerRadius: Theme.groupCorner).strokeBorder(Theme.line).allowsHitTesting(false).accessibilityHidden(true) }
            .gloss(.rect(cornerRadius: Theme.groupCorner), shine: 0.5, shadow: 0.05)
    }
}

/// A sentence that stands where rows would be.
struct GroupNote: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true).padding(.vertical, Theme.gap).frame(maxWidth: .infinity, alignment: .leading).lined() }
}

/// A list of things on a card. It scrolls when there are more than fit, and shows more in a taller window.
struct LongList<Content: View>: View {
    let count: Int
    var most = 4
    @ViewBuilder let content: Content
    @NearbyPanel private var panel
    @ViewState private var full = PanelState.listHeight
    /// How far down the end of the list is, and how much of it can be seen.
    @ViewState private var bottom = CGFloat.infinity
    @ViewState private var drawn: CGFloat = 0
    private var hasMoreBelow: Bool { bottom > drawn + Theme.tight }

    var body: some View {
        if count > most {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) { content }
                    .onGeometry({ $0.size.height }) { full = $0; panel?.listChanged(full: $0) }
                    .onGeometry({ $0.frame(in: .named("LongList")).maxY }) { bottom = $0 }
                    .padding(.horizontal, Theme.gap) // inside, or focus rings would be cut off
            }
            .coordinateSpace(name: "LongList")
            .padding(.horizontal, -Theme.gap)
            .frame(height: min(full, PanelState.listHeight + (panel?.listRoom ?? 0)))
            // Fades out at the bottom, because rows can end exactly there and look like all of them.
            .mask { VStack(spacing: 0) { Rectangle(); LinearGradient(colors: [.black, .black.opacity(hasMoreBelow ? 0.05 : 1)], startPoint: .top, endPoint: .bottom).frame(height: 44) }.padding(.horizontal, -Theme.gap) }
            .onGeometry({ $0.size.height }) { drawn = $0; panel?.listChanged(drawn: $0) }
            .onDisappear { panel?.listIsGone() }
        } else { content }
    }
}

/// Icon, name and one quiet detail, with a button or nothing at the end.
struct GroupRow<Leading: View, Trailing: View>: View {
    let name: String
    var detail: String?
    var nameLines = 1
    var isLined = true
    /// Not when a switch at the end already says it.
    var isNameSpoken = true
    @ViewBuilder let leading: Leading
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(spacing: Theme.gap) {
            leading.accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(name).lineLimit(nameLines).truncationMode(nameLines > 1 ? .tail : .middle).fixedSize(horizontal: false, vertical: true).help(name).accessibilityHidden(!isNameSpoken)
                if let detail { Text(detail).font(Theme.detail).foregroundStyle(Theme.quiet).lineLimit(2).fixedSize(horizontal: false, vertical: true) }
            }
            .padding(.vertical, Theme.tight + 2)
            Spacer(minLength: Theme.tight)
            trailing
        }
        .frame(minHeight: Theme.row).overlay(alignment: .top) { if isLined { Color.clear.lined() } }
    }
}

/// A row that can be clicked anywhere, and says so with a chevron.
struct RowButton<Leading: View>: View {
    let name: String
    var detail: String?
    var nameLines = 1
    /// What a click does, when that isn't "show more about this".
    var hint: String?
    var trailing = "chevron.right"
    @ViewBuilder let leading: Leading
    let run: () -> Void

    var body: some View {
        Button(action: run) {
            GroupRow(name: name, detail: detail, nameLines: nameLines) { leading } trailing: {
                Image(systemName: trailing).font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.quiet).accessibilityHidden(true)
            }
        }
        .buttonStyle(RowButtonStyle()).help(hint ?? "").accessibilityLabel([name, detail].compactMap { $0 }.joined(separator: ". ")).accessibilityHint(hint ?? "")
    }
}

/// Two buttons in one row: the drive itself, which shows where it works, and Eject.
struct DriveRow<Icon: View>: View {
    let name: String
    let detail: String?
    let canOpen: Bool
    let isBusy: Bool
    @ViewBuilder let icon: Icon
    let onOpen: () -> Void
    let onEject: () -> Void

    var body: some View {
        HStack(spacing: Theme.tight * 2) {
            if canOpen {
                Button(action: onOpen) { GroupRow(name: name, detail: detail, isLined: false) { icon } trailing: { EmptyView() } }
                    .buttonStyle(RowButtonStyle()).help(Labels.formatHint).accessibilityLabel([name, detail].compactMap { $0 }.joined(separator: ". ")).accessibilityHint(Labels.formatHint)
            } else { GroupRow(name: name, detail: detail, isLined: false) { icon } trailing: { EmptyView() } }
            Button(Labels.eject, action: onEject).buttonStyle(PanelButtonStyle()).disabled(isBusy).accessibilityLabel(Labels.ejectName(name))
        }
        .lined()
    }
}

extension View {
    /// A thin line above. The surface hides the first one, because rows come from several lists that can each be empty.
    func lined() -> some View { overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 1).accessibilityHidden(true).allowsHitTesting(false) } }
}
