import AppKit

/// Accepts files and drives dropped on it or on anything inside it.
class DropView: NSView {
    var onHover: (Bool) -> Void = { _ in }
    var onDrop: ([URL]) -> Void = { _ in }

    override init(frame: NSRect) {
        super.init(frame: frame)
        registerForDraggedTypes([.fileURL])
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("not used") }

    private func urls(_ info: NSDraggingInfo) -> [URL] {
        info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
    }
    override func draggingEntered(_ info: NSDraggingInfo) -> NSDragOperation {
        guard !urls(info).isEmpty else { return [] }
        onHover(true)
        // We only look, so any operation the source offers will do. Never "move" or "delete".
        let offered = info.draggingSourceOperationMask
        return [NSDragOperation.generic, .link, .copy].first { offered.contains($0) } ?? []
    }
    override func draggingExited(_ info: NSDraggingInfo?) { onHover(false) }
    override func draggingEnded(_ info: NSDraggingInfo) { onHover(false) }
    override func performDragOperation(_ info: NSDraggingInfo) -> Bool {
        let urls = urls(info)
        guard !urls.isEmpty else { return false }
        onDrop(urls)
        return true
    }
}

/// Lies over the menu bar button. Clicks fall through to the button, drops don't.
final class ClickThroughDropView: DropView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
