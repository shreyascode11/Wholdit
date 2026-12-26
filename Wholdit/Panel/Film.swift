#if DEBUG
import SwiftUI
import WholditKit

/// `Wholdit --film <folder>` plays a made-up eject in the real window and photographs it, for the README and to check the motion.
/// `--photos <folder>` takes one picture each of a few cards. Both show only our own windows, because glass is drawn by macOS and is missing in `--snapshots`.
@MainActor enum Film {
    private static let size = NSSize(width: 760, height: 480)

    /// Something nice to shine through the glass.
    private struct Backdrop: View {
        let isDark: Bool
        /// With `--on black`, `white` or `red`, to measure the contrast of the text over the worst that can be behind the glass.
        static let plain: Color? = Snapshots.folder("--on").map { ["black": .black, "white": .white, "red": .red][$0.lastPathComponent] ?? .gray }
        var body: some View { if let plain = Self.plain { plain } else { blobs } }
        @ViewBuilder private var blobs: some View {
            let base = isDark ? Color(red: 0.07, green: 0.12, blue: 0.14) : Color(red: 0.99, green: 0.93, blue: 0.85)
            let warm = isDark ? Color(red: 0.55, green: 0.24, blue: 0.24) : Color(red: 1, green: 0.72, blue: 0.62), cool = isDark ? Color(red: 0.05, green: 0.42, blue: 0.4) : Color(red: 0.55, green: 0.86, blue: 0.82), sun = isDark ? Color(red: 0.5, green: 0.36, blue: 0.14) : Color(red: 1, green: 0.86, blue: 0.55)
            ZStack {
                base
                Circle().fill(warm).frame(width: 460).blur(radius: 70).offset(x: -260, y: -130)
                Circle().fill(cool).frame(width: 520).blur(radius: 80).offset(x: 270, y: 120)
                Circle().fill(sun).frame(width: 320).blur(radius: 70).offset(x: 170, y: -210)
                Circle().fill(cool.opacity(0.7)).frame(width: 260).blur(radius: 60).offset(x: -250, y: 220)
            }
            .frame(width: Film.size.width, height: Film.size.height).clipped()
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

    private static func set(_ model: DriveModel, isDark: Bool, ports: PortModel? = nil, files: FileModel? = nil, sleep: SleepModel? = nil, sounds: SoundModel? = nil) -> (windows: [NSWindow], controller: PanelController) {
        let corner = NSScreen.main?.visibleFrame.origin ?? .zero
        let back = NSWindow(contentRect: NSRect(origin: NSPoint(x: corner.x + 20, y: corner.y + 20), size: size), styleMask: .borderless, backing: .buffered, defer: false)
        back.contentView = NSHostingView(rootView: Backdrop(isDark: isDark))
        back.isReleasedWhenClosed = false
        back.level = .floating
        back.ignoresMouseEvents = true
        let calm = SleepModel.samples().first { $0.name == "sleep-none" }!.model
        let controller = PanelController(model: model, ports: ports ?? PortModel.samples()[0].model, files: files ?? FileModel(), sleep: sleep ?? calm, sounds: sounds ?? SoundModel.samples()[0].model, focus: FocusModel(), preferences: Snapshots.preferences(seen: true))
        let window = controller.windowForSnapshots
        window.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
        window.ignoresMouseEvents = true
        back.orderFrontRegardless()
        window.setFrameTopLeftPoint(NSPoint(x: back.frame.midX - window.frame.width / 2, y: back.frame.maxY - 60))
        window.orderFrontRegardless()
        return ([window, back], controller)
    }
    private static func finish() { UserDefaults.standard.removePersistentDomain(forName: Snapshots.suite); NSApp.terminate(nil) }

    static func record(to folder: URL, isDark: Bool) {
        Task {
            let samples = DriveModel.samples(), model = samples[0].model
            @MainActor func state(_ name: String) -> DriveState { samples.first { $0.name == name }!.model.state }
            model.pretend(.idle, drives: 1)
            let (windows, controller) = set(model, isDark: isDark)
            try? await Task.sleep(for: .milliseconds(800))
            let start = ProcessInfo.processInfo.systemUptime
            var steps: [(Double, @MainActor () -> Void)] = [(1.2, { model.pretend(state("inspecting")) }), (2.8, { model.pretend(state("blocked")) }), (5, { model.pretend(state("waiting")) }), (7.6, { model.pretend(state("done")) }), (10, { model.pretend(.idle) })]
            var log = "", frames: [(Int, CGImage)] = [], n = 0
            while true {
                let now = ProcessInfo.processInfo.systemUptime - start
                if now > 11 { break }
                if let step = steps.first, now >= step.0 { step.1(); steps.removeFirst() }
                if let image = photo(of: windows) { frames.append((n, image)); log += "\(n) \(String(format: "%.3f", now)) \(windows[0].frame.height) \(windows[0].frame.maxY)\n"; n += 1 }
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
            for (n, image) in frames { try? NSBitmapImageRep(cgImage: image).representation(using: .jpeg, properties: [.compressionFactor: 0.95])?.write(to: folder.appendingPathComponent(String(format: "%04d.jpg", n))) }
        }
    }

    static func photograph(to folder: URL) {
        Task {
            SceneView.standsStill = true
            let drives = DriveModel.samples()
            func drive(_ name: String) -> DriveModel { drives.first { $0.name == name }!.model }
            for isDark in [false, true] {
                var cards: [(String, (windows: [NSWindow], controller: PanelController))] = []
                for name in ["blocked", "waiting", "done"] { cards.append((name, set(drive(name), isDark: isDark))) }
                let start = DriveModel.samples()[0].model
                start.pretend(.idle, drives: 1)
                cards.append(("start", set(start, isDark: isDark, sleep: SleepModel.samples()[0].model)))
                for name in ["file-locked", "file-open"] { cards.append((name, set(drive("idle"), isDark: isDark, files: FileModel.samples().first { $0.name == name }!.model))) }
                cards.append(("port-held", set(drive("idle"), isDark: isDark, ports: PortModel.samples().first { $0.name == "port-held" }!.model)))
                cards.append(("sleep-app", set(drive("idle"), isDark: isDark, sleep: SleepModel.samples().first { $0.name == "sleep-app" }!.model)))
                cards.append(("tab-one", set(drive("idle"), isDark: isDark, sounds: SoundModel.samples().first { $0.name == "tab-one" }!.model)))
                for (name, card) in cards where Snapshots.folder("--only").map({ $0.lastPathComponent == name }) ?? true {
                    card.windows[1].orderFrontRegardless()
                    card.windows[0].orderFrontRegardless()
                    try? await Task.sleep(for: .milliseconds(500))
                    if let image = photo(of: card.windows) { try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: folder.appendingPathComponent("\(name)-\(isDark ? "dark" : "light").png")) }
                    card.windows.forEach { $0.orderOut(nil) }
                }
            }
            finish()
        }
    }
}
#endif
