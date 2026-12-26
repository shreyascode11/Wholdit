import SwiftUI
import WholditKit

/// A titled group of rows on the start screen.
struct SectionGroup<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.tight + 2) {
            Text(title).font(Theme.detail.weight(.semibold)).foregroundStyle(Theme.quiet).padding(.leading, Theme.tight).accessibilityAddTraits(.isHeader)
            GroupSurface { content }
        }
    }
}

struct GroupSurface<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(.horizontal, Theme.gap).padding(.vertical, Theme.tight)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.group, in: .rect(cornerRadius: Theme.groupCorner))
            .overlay { RoundedRectangle(cornerRadius: Theme.groupCorner).strokeBorder(Theme.line).allowsHitTesting(false).accessibilityHidden(true) }
    }
}

/// A sentence that stands where rows would be.
struct GroupNote: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true).padding(.vertical, Theme.tight * 2) }
}

/// A list of things on a card. It scrolls when there are more than fit, and shows more in a taller window.
struct LongList<Content: View>: View {
    let count: Int
    var most = 4
    @ViewBuilder let content: Content
    @Environment(PanelState.self) private var panel: PanelState?
    @ViewState private var full = PanelState.listHeight

    var body: some View {
        if count > most {
            ScrollView { content.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { full = $0; panel?.listChanged(full: $0) } }
                .frame(height: min(full, PanelState.listHeight + (panel?.listRoom ?? 0)))
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { panel?.listChanged(drawn: $0) }
                .onDisappear { panel?.listIsGone() }
        } else { content }
    }
}

/// Icon, name, one quiet detail and one button.
struct GroupRow<Leading: View, Trailing: View>: View {
    let name: String
    var detail: String?
    var nameLines = 1
    @ViewBuilder let leading: Leading
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(spacing: Theme.gap) {
            leading.accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(name).lineLimit(nameLines).truncationMode(nameLines > 1 ? .tail : .middle).fixedSize(horizontal: false, vertical: true).help(name)
                if let detail { Text(detail).font(Theme.detail).foregroundStyle(Theme.quiet).lineLimit(2).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: Theme.tight)
            trailing
        }
        .frame(minHeight: Theme.row)
    }
}

/// Up to a few rows, then a scrolling list. The half row at the bottom and a line below say that there is more.
struct GroupRows<Item: Identifiable, Row: View>: View {
    let items: [Item]
    let shown: Double
    @ViewBuilder let row: (Item) -> Row

    var body: some View {
        // One more row costs less than scrolling for it.
        if Double(items.count) > shown.rounded(.up) {
            ScrollView { rows }.frame(height: Theme.row * shown)
            Text(Labels.scrollHint(items.count)).font(Theme.detail).foregroundStyle(Theme.quiet).padding(.vertical, Theme.tight)
        } else { rows }
    }
    private var rows: some View {
        VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { i, item in
                if i > 0 { Rectangle().fill(Theme.line).frame(height: 1).accessibilityHidden(true) }
                row(item)
            }
        }
    }
}
