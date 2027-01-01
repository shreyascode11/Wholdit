#if DEBUG
import SwiftUI
import WholditKit

/// `Wholdit --film <folder>` plays a made-up eject in the real window and photographs it, for the README and to check the motion.
/// `--photos <folder>` takes one picture each of a few cards. Both show only our own windows, because glass is drawn by macOS and is missing in `--snapshots`.
@MainActor enum Film {
    private static let size = NSSize(width: 640, height: 500)

    /// Something nice to shine through the glass.
    private struct Backdrop: View {
        let isDark: Bool
        /// With `--on black`, `white` or `red`, to measure the contrast of the text over the worst that can be behind the glass.
        static let plain: Color? = Snapshots.folder("--on").map { ["black": .black, "white": .white, "red": .red][$0.lastPathComponent] ?? .gray }
        var body: some View { if let plain = Self.plain { plain } else { blobs } }
        @ViewBuilder private var blobs: some View {
            let base = isDark ? Color(red: 0.07, green: 0.12, blue: 0.14) : Color(red: 0.99, green: 0.93, blue: 0.85)
            let warm = isDark ? Color(red: 0.55, green: 0.24, blue: 0.24) : Color(red: 1, green: 0.72, blue: 0.62), cool = isDark ? Color(red: 0.05, green: 0.42, blue: 0.4) : Color(red: 0.55, green: 0.86, blue: 0.82), sun = isDark ? Color(red: 0.5, green: 0.36, blue: 0.14) : Color(red: 1, green: 0.86, blue: 0.55)
            GeometryReader { room in ZStack {
                base
                Circle().fill(warm).frame(width: 460).blur(radius: 70).offset(x: -260, y: -130)
                Circle().fill(cool).frame(width: 520).blur(radius: 80).offset(x: 270, y: 120)
                Circle().fill(sun).frame(width: 320).blur(radius: 70).offset(x: 170, y: -210)
                Circle().fill(cool.opacity(0.7)).frame(width: 260).blur(radius: 60).offset(x: -250, y: 220)
            }
            .frame(width: 760, height: 480).scaleEffect(max(room.size.width / 760, room.size.height / 480)).frame(width: room.size.width, height: room.size.height).clipped() }
        }
    }

    /// macOS lets every app photograph its own windows. The function is hidden from Swift since macOS 15, so this is for debug builds only.
    private static func photo(of windows: [NSWindow]) -> CGImage? {
        typealias Take = @convention(c) (CGRect, CFArray, UInt32) -> Unmanaged<CGImage>?
        guard let library = dlopen("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics", RTLD_NOW), let function = dlsym(library, "CGWindowListCreateImageFromArray") else { return nil }
        var ids: [UnsafeRawPointer?] = windows.map { UnsafeRawPointer(bitPattern: $0.windowNumber) }
        guard let list = CFArrayCreate(nil, &ids, ids.count, nil), let back = windows.last else { return nil }
        let top = (NSScreen.screens.first?.frame.height ?? 0) - back.frame.maxY
        return unsafeBitCast(function, to: Take.self)(CGRect(x: back.frame.minX, y: top, width: back.frame.width, height: back.frame.height), list, 0)?.takeRetainedValue()
    }

    private static func set(_ model: DriveModel, isDark: Bool, ports: PortModel? = nil, files: FileModel? = nil, sleep: SleepModel? = nil, sounds: SoundModel? = nil, format: FormatModel? = nil, sensors: SensorModel? = nil, net: NetModel? = nil, heat: HeatModel? = nil, memory: MemoryModel? = nil) -> (windows: [NSWindow], controller: PanelController) {
        let corner = NSScreen.main?.visibleFrame.origin ?? .zero
        let back = NSWindow(contentRect: NSRect(origin: NSPoint(x: corner.x + 20, y: corner.y + 20), size: size), styleMask: .borderless, backing: .buffered, defer: false)
        back.contentView = NSHostingView(rootView: Backdrop(isDark: isDark))
        back.isReleasedWhenClosed = false
        back.level = .floating
        back.ignoresMouseEvents = true
        let calm = SleepModel.samples().first { $0.name == "sleep-none" }!.model
        let controller = PanelController(model: model, ports: ports ?? PortModel.samples()[0].model, files: files ?? FileModel(), sleep: sleep ?? calm, sounds: sounds ?? SoundModel.samples()[0].model, focus: FocusModel(), preferences: Snapshots.preferences(seen: true), update: UpdateModel.samples()[0].model, format: format ?? FormatModel(), sensors: sensors ?? SensorModel(), net: net ?? NetModel(), heat: heat ?? HeatModel(), memory: memory ?? MemoryModel())
        let window = controller.windowForSnapshots
        window.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
        window.ignoresMouseEvents = true
        back.orderFrontRegardless()
        window.setFrameTopLeftPoint(NSPoint(x: back.frame.midX - window.frame.width / 2, y: back.frame.maxY - 36))
        window.orderFrontRegardless()
        return ([window, back], controller)
    }
    private static func finish() { UserDefaults.standard.removePersistentDomain(forName: Snapshots.suite); NSApp.terminate(nil) }

    /// Drawn here, because the picture macOS gives has the colours that this Mac's owner chose.
    private struct Arrow: View {
        var body: some View {
            GeometryReader { room in
                let s = room.size.width / 14
                let arrow = Path { p in p.addLines([(1, 1), (1, 16), (4.6, 12.7), (6.9, 18.2), (9.3, 17.2), (7, 11.8), (12, 11.8)].map { CGPoint(x: $0.0 * s, y: $0.1 * s) }); p.closeSubpath() }
                arrow.fill(.black).overlay { arrow.stroke(.white, style: StrokeStyle(lineWidth: 1.3 * s, lineJoin: .round)) }.shadow(color: .black.opacity(0.35), radius: 1.5, y: 1)
            }
        }
    }
    /// Only in the film: shows what gets clicked. The real pointer is not touched.
    @MainActor private final class Pointer {
        let window: NSWindow
        private let picture = NSHostingView(rootView: Arrow()), full = CGSize(width: 14, height: 21)
        /// When it has to be where, from the top left corner of the window. A click comes at the end of a stay.
        private let path: [(Double, CGPoint)]
        private let clicks: [Double]
        init(path: [(Double, CGPoint)], clicks: [Double]) {
            (self.path, self.clicks) = (path, clicks)
            window = NSWindow(contentRect: NSRect(origin: .zero, size: NSSize(width: 60, height: 60)), styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = false
            window.level = .floating
            window.ignoresMouseEvents = true
            window.contentView?.addSubview(picture)
        }
        func move(_ now: Double, in corner: CGPoint) {
            var at = path[0].1
            for (a, b) in zip(path, path.dropFirst()) where now >= a.0 {
                let t = min(1, (now - a.0) / (b.0 - a.0)), eased = t * t * (3 - 2 * t)
                at = CGPoint(x: a.1.x + (b.1.x - a.1.x) * eased, y: a.1.y + (b.1.y - a.1.y) * eased)
            }
            let press = clicks.map { max(0, 1 - abs(now - $0) / 0.12) }.max() ?? 0, scale = 1 - 0.18 * press
            picture.frame = NSRect(x: 0, y: 60 - full.height * 1.4 * scale, width: full.width * 1.4 * scale, height: full.height * 1.4 * scale)
            window.setFrameOrigin(NSPoint(x: corner.x + at.x, y: corner.y - at.y - 60))
        }
    }

    static func record(to folder: URL, isDark: Bool) {
        Task {
            let samples = DriveModel.samples(), model = samples[0].model
            @MainActor func state(_ name: String) -> DriveState { samples.first { $0.name == name }!.model.state }
            model.pretend(.idle, drives: 1)
            let (scene, controller) = set(model, isDark: isDark)
            let away = CGPoint(x: 370, y: 330), eject = CGPoint(x: 302, y: 243), quit = CGPoint(x: 306, y: 243)
            let pointer = Pointer(path: [(0.2, away), (1.3, eject), (2.2, eject), (3, away), (3.9, away), (5, quit), (5.5, quit), (6.3, away)], clicks: [1.5, 5.2])
            pointer.move(0, in: CGPoint(x: scene[0].frame.minX, y: scene[0].frame.maxY))
            pointer.window.orderFrontRegardless()
            let windows = [pointer.window] + scene
            try? await Task.sleep(for: .milliseconds(800))
            let start = ProcessInfo.processInfo.systemUptime
            var steps: [(Double, @MainActor () -> Void)] = [(1.55, { model.pretend(state("inspecting")) }), (3.1, { model.pretend(state("blocked")) }), (5.25, { model.pretend(state("waiting")) }), (7.6, { model.pretend(state("done")) }), (10.2, { model.pretend(.idle) })]
            var log = "", frames: [(Int, CGImage)] = [], n = 0
            while true {
                let now = ProcessInfo.processInfo.systemUptime - start
                if now > 11.2 { break }
                pointer.move(now, in: CGPoint(x: scene[0].frame.minX, y: scene[0].frame.maxY))
                if let step = steps.first, now >= step.0 { step.1(); steps.removeFirst() }
                if let image = photo(of: windows) { frames.append((n, image)); log += "\(n) \(String(format: "%.3f", now)) \(scene[0].frame.height) \(scene[0].frame.maxY)\n"; n += 1 }
                if frames.count >= 40 { let done = frames; frames = []; save(done, to: folder) }
                try? await Task.sleep(for: .milliseconds(8))
            }
            save(frames, to: folder)
            try? log.write(to: folder.appendingPathComponent("log.txt"), atomically: true, encoding: .utf8)
            _ = controller
            await writing?.value
            finish()
        }
    }
    /// In the background, or every photo would hold up the next one.
    private static var writing: Task<Void, Never>?
    private static func save(_ frames: [(Int, CGImage)], to folder: URL) {
        let before = writing
        writing = Task.detached {
            await before?.value
            for (n, image) in frames { try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: folder.appendingPathComponent(String(format: "%04d.png", n))) }
        }
    }

    /// Walks through the tour in its real window.
    static func tour(to folder: URL) {
        Task {
            let controller = TourController(preferences: Snapshots.preferences(seen: false)), corner = NSScreen.main?.visibleFrame.origin ?? .zero
            controller.show()
            guard let (window, tour) = controller.filmed else { return finish() }
            let back = NSWindow(contentRect: NSRect(origin: NSPoint(x: corner.x + 20, y: corner.y + 20), size: TourView.size), styleMask: .borderless, backing: .buffered, defer: false)
            back.contentView = NSHostingView(rootView: Backdrop(isDark: CommandLine.arguments.contains("dark")))
            back.isReleasedWhenClosed = false
            for w in [window, back] { w.level = .floating; w.ignoresMouseEvents = true }
            window.setFrameOrigin(back.frame.origin)
            back.orderFrontRegardless()
            window.orderFrontRegardless()
            let start = ProcessInfo.processInfo.systemUptime
            var steps: [(Double, @MainActor () -> Void)] = [(4, { tour.letGo() }), (5, { tour.drag(200) }), (6.8, { tour.pullOff() }), (9.6, { tour.pullCard() }), (10.8, { tour.pullCard() }), (12, { tour.topic = .sound }), (13, { tour.pullCard() }), (14.4, { tour.go(to: .more) }), (15.6, { controller.home = { NSRect(x: back.frame.maxX - 120, y: back.frame.maxY - 26, width: 24, height: 22) }; window.performClose(nil) })]
            var frames: [(Int, CGImage)] = []
            while ProcessInfo.processInfo.systemUptime - start < 16.8 {
                let now = ProcessInfo.processInfo.systemUptime - start
                if (2.6..<3.8).contains(now) { tour.drag((now - 2.6) * 90) } // someone pulls, but lets go again
                if let step = steps.first, now >= step.0 { step.1(); steps.removeFirst() }
                if let image = photo(of: [controller.flying, controller.isShown ? window : nil, back].compactMap { $0 }) { frames.append((Int(now * 1000), image)) }
                if frames.count >= 40 { let done = frames; frames = []; save(done, to: folder) }
                try? await Task.sleep(for: .milliseconds(30))
            }
            save(frames, to: folder)
            await writing?.value
            finish()
        }
    }

    static func photograph(to folder: URL) {
        Task {
            SceneView.standsStill = true
            let drives = DriveModel.samples()
            func drive(_ name: String) -> DriveModel { drives.first { $0.name == name }!.model }
            for isDark in [false, true] {
                let start = DriveModel.samples()[0].model
                start.pretend(.idle, drives: 1)
                @MainActor func file(_ name: String) -> FileModel { FileModel.samples().first { $0.name == name }!.model }
                let cards: [(String, @MainActor () -> (windows: [NSWindow], controller: PanelController))] = [
                    ("blocked", { set(drive("blocked"), isDark: isDark) }), ("waiting", { set(drive("waiting"), isDark: isDark) }), ("done", { set(drive("done"), isDark: isDark) }),
                    ("start", { set(start, isDark: isDark, sleep: SleepModel.samples()[0].model) }),
                    ("file-locked", { set(drive("idle"), isDark: isDark, files: file("file-locked")) }), ("file-open", { set(drive("idle"), isDark: isDark, files: file("file-open")) }),
                    ("port-held", { set(drive("idle"), isDark: isDark, ports: PortModel.samples().first { $0.name == "port-held" }!.model) }),
                    ("sleep-app", { set(drive("idle"), isDark: isDark, sleep: SleepModel.samples().first { $0.name == "sleep-app" }!.model) }),
                    ("format-mac", { set(drive("idle"), isDark: isDark, format: FormatModel.samples().first { $0.name == "format-mac" }!.model) }), ("format-saved", { set(drive("idle"), isDark: isDark, format: FormatModel.samples().first { $0.name == "format-saved" }!.model) }),
                    ("memory-high", { set(drive("idle"), isDark: isDark, memory: MemoryModel.samples().first { $0.name == "memory-high" }!.model) }),
                    ("heat-leader", { set(drive("idle"), isDark: isDark, heat: HeatModel.samples().first { $0.name == "heat-leader" }!.model) }),
                    ("net-leader", { set(drive("idle"), isDark: isDark, net: NetModel.samples().first { $0.name == "net-leader" }!.model) }), ("sensor-call", { set(drive("idle"), isDark: isDark, sensors: SensorModel.samples().first { $0.name == "sensor-call" }!.model) }),
                    ("tab-one", { set(drive("idle"), isDark: isDark, sounds: SoundModel.samples().first { $0.name == "tab-one" }!.model) }),
                ]
                for (name, make) in cards where Snapshots.folder("--only").map({ $0.lastPathComponent == name }) ?? true {
                    let card = make(), (window, back) = (card.windows[0], card.windows[1])
                    try? await Task.sleep(for: .milliseconds(600)) // until the window has its height
                    // The same margin around every card, however tall it is.
                    back.setFrame(NSRect(origin: back.frame.origin, size: NSSize(width: window.frame.width + 96, height: window.frame.height + 84)), display: true)
                    window.setFrameTopLeftPoint(NSPoint(x: back.frame.midX - window.frame.width / 2, y: back.frame.maxY - 36))
                    try? await Task.sleep(for: .milliseconds(700))
                    if let image = photo(of: card.windows) { try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: folder.appendingPathComponent("\(name)-\(isDark ? "dark" : "light").png")) }
                    card.windows.forEach { $0.orderOut(nil) }
                }
            }
            finish()
        }
    }
}
#endif
