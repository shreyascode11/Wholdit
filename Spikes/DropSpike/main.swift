// M0 spike. Three drop targets, so one hand test decides the design:
//   A = transparent subview, hitTest returns nil (clicks fall through)
//   B = transparent subview that takes the click and forwards it
//   panel = ordinary window as the fallback target
// Everything is logged on screen and in ~/Library/Logs/UnstickDropSpike.log
import AppKit

let logURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/UnstickDropSpike.log")
let textView = NSTextView()
func log(_ s: String) {
    let line = s + "\n"
    textView.textStorage?.append(NSAttributedString(string: line, attributes: [
        .font: NSFont.monospacedSystemFont(ofSize: 11, weight: .regular), .foregroundColor: NSColor.labelColor]))
    textView.scrollToEndOfDocument(nil)
    if let h = try? FileHandle(forWritingTo: logURL) { h.seekToEndOfFile(); h.write(Data(line.utf8)); try? h.close() }
}

func probe(_ url: URL) {
    var st = stat()
    log("  lstat: \(lstat(url.path, &st) == 0 ? "ok" : "errno \(errno)")")
    var isDir: ObjCBool = false
    FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir)
    if isDir.boolValue {
        do { log("  list folder: ok, \(try FileManager.default.contentsOfDirectory(atPath: url.path).count) items") }
        catch { log("  list folder: \((error as NSError).domain) \((error as NSError).code)") }
    } else {
        let fd = open(url.path, O_RDONLY)
        if fd >= 0 { log("  open for reading: ok"); close(fd) } else { log("  open for reading: errno \(errno)") }
    }
    let keys: Set<URLResourceKey> = [.volumeURLKey, .volumeNameKey, .isVolumeKey, .isUserImmutableKey, .volumeIsInternalKey, .volumeIsEjectableKey, .volumeIsRemovableKey]
    do {
        let v = try url.resourceValues(forKeys: keys)
        log("  isVolume=\(String(describing: v.isVolume)) volume=\(v.volume?.path ?? "nil") name=\(v.volumeName ?? "nil") internal=\(String(describing: v.volumeIsInternal)) ejectable=\(String(describing: v.volumeIsEjectable)) removable=\(String(describing: v.volumeIsRemovable)) locked=\(String(describing: v.isUserImmutable))")
    } catch { log("  resourceValues: \(error.localizedDescription)") }
}

class DropView: NSView {
    let label: String
    init(_ label: String, frame: NSRect) {
        self.label = label
        super.init(frame: frame)
        registerForDraggedTypes([.fileURL, .URL, NSPasteboard.PasteboardType("NSFilenamesPboardType")])
    }
    required init?(coder: NSCoder) { fatalError() }
    override func draggingEntered(_ s: NSDraggingInfo) -> NSDragOperation {
        log("[\(label)] draggingEntered, source mask=\(s.draggingSourceOperationMask.rawValue)")
        return s.draggingSourceOperationMask.contains(.generic) ? .generic : s.draggingSourceOperationMask.intersection([.copy, .link])
    }
    override func draggingExited(_ s: NSDraggingInfo?) { log("[\(label)] draggingExited") }
    override func performDragOperation(_ s: NSDraggingInfo) -> Bool {
        let pb = s.draggingPasteboard
        log("[\(label)] DROP items=\(pb.pasteboardItems?.count ?? 0)")
        for (i, item) in (pb.pasteboardItems ?? []).enumerated() { log("  item \(i) types: \(item.types.map(\.rawValue).joined(separator: ", "))") }
        let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        if urls.isEmpty { log("  no file URL on the pasteboard") }
        for u in urls { log("  url: \(u.absoluteString)"); probe(u) }
        return true
    }
}
final class PassThrough: DropView { override func hitTest(_ p: NSPoint) -> NSView? { nil } }
final class Forwarding: DropView {
    override func acceptsFirstMouse(for e: NSEvent?) -> Bool { true }
    override func mouseDown(with e: NSEvent) { (superview as? NSButton)?.performClick(nil) }
}

final class App: NSObject, NSApplicationDelegate {
    var a: NSStatusItem!, b: NSStatusItem!, window: NSWindow!
    var clicks = ["A": 0, "B": 0]
    func applicationDidFinishLaunching(_ n: Notification) {
        FileManager.default.createFile(atPath: logURL.path, contents: nil)
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 760, height: 420), styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        window.title = "Unstick drop spike"
        window.isReleasedWhenClosed = false
        let content = DropView("panel", frame: window.contentLayoutRect)
        let scroll = NSScrollView(frame: content.bounds.insetBy(dx: 40, dy: 40))
        scroll.autoresizingMask = [.width, .height]; scroll.hasVerticalScroller = true
        textView.frame = scroll.bounds; textView.autoresizingMask = [.width]; textView.isEditable = false
        textView.unregisterDraggedTypes()
        scroll.documentView = textView; content.addSubview(scroll); window.contentView = content
        log("macOS \(ProcessInfo.processInfo.operatingSystemVersionString)")
        a = make("A") { PassThrough("icon A", frame: $0) }
        b = make("B") { Forwarding("icon B", frame: $0) }
        let test = CommandLine.arguments.contains("--selftest")
        if !test { window.center(); window.orderFrontRegardless(); log("Click A and B, then drag things onto A, B and this window's edge.") }
        // --probe <path>: read a path that was NOT dropped (the control for the Trash test).
        if let i = CommandLine.arguments.firstIndex(of: "--probe") {
            log("probe without a drop: \(CommandLine.arguments[i + 1])"); probe(URL(fileURLWithPath: CommandLine.arguments[i + 1]))
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                for (k, x) in [("A", self.a!), ("B", self.b!)] { log("[icon \(k)] frame=\(x.button!.window!.frame) visible=\(x.isVisible) occluded=\(!x.button!.window!.occlusionState.contains(.visible))") }
                NSApp.terminate(nil)
            }
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            guard !test else { return }
            for (k, x) in [("A", self.a!), ("B", self.b!)] { log("[icon \(k)] macOS says visible: \(x.button!.window!.occlusionState.contains(.visible)), x=\(x.button!.window!.frame.minX)") }
            log("If you can't see U·A and U·B, the menu bar is full: quit a few menu bar apps and reopen this.")
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { if test { self.selfTest() } }
    }
    func make(_ t: String, _ view: (NSRect) -> NSView) -> NSStatusItem {
        let i = NSStatusBar.system.statusItem(withLength: 44)
        i.button!.title = "U·\(t)"; i.button!.target = self; i.button!.action = #selector(clicked(_:)); i.button!.identifier = .init(t)
        let v = view(i.button!.bounds); v.autoresizingMask = [.width, .height]; i.button!.addSubview(v)
        return i
    }
    @objc func clicked(_ s: NSButton) { let k = s.identifier!.rawValue; clicks[k]! += 1; log("[icon \(k)] click \(clicks[k]!)") }

    // In-process events only: this never moves the real cursor.
    func selfTest() {
        for (k, item) in [("A", a!), ("B", b!)] {
            let btn = item.button!, w = btn.window!
            let p = btn.convert(NSPoint(x: btn.bounds.midX, y: btn.bounds.midY), to: nil)
            log("[icon \(k)] window=\(type(of: w)) frame=\(w.frame) hit=\(w.contentView?.hitTest(p).map { "\(type(of: $0))" } ?? "nil")")
            func ev(_ t: NSEvent.EventType) -> NSEvent { NSEvent.mouseEvent(with: t, location: p, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)! }
            NSApp.postEvent(ev(.leftMouseUp), atStart: false)
            w.sendEvent(ev(.leftMouseDown))
        }
        // Control for the Trash question: no drag, so no access granted by a drop.
        let f = FileManager.default.temporaryDirectory.appendingPathComponent("unstick-spike-trash-test.txt")
        try? "test".write(to: f, atomically: true, encoding: .utf8)
        var out: NSURL?
        do { try FileManager.default.trashItem(at: f, resultingItemURL: &out); log("trashed own test file"); probe(out! as URL) } catch { log("trashItem: \(error)") }
        log("Trash folder itself:"); probe(FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash"))
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { log("clicks: \(self.clicks)"); NSApp.terminate(nil) }
    }
}
let app = NSApplication.shared
let delegate = App()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
