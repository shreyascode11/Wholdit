#if DEBUG
import SwiftUI
import WholditKit

/// `Wholdit --snapshots <folder>` draws every screen with made-up data, in light and dark.
/// With `--only light`, `dark` or `windows` it draws only those, so that all three can run at the same time.
@MainActor enum Snapshots {
    static var folder: URL? { folder("--snapshots") }
    static func folder(_ option: String) -> URL? {
        guard let i = CommandLine.arguments.firstIndex(of: option), CommandLine.arguments.count > i + 1 else { return nil }
        return URL(fileURLWithPath: CommandLine.arguments[i + 1])
    }

    private static let suite = "wholdit.snapshots.\(ProcessInfo.processInfo.processIdentifier)"
    /// Never touches the real settings.
    private static func preferences(seen: Bool) -> Preferences {
        let p = Preferences(store: UserDefaults(suiteName: suite)!)
        p.hasSeenWelcome = seen
        return p
    }

    private static func screens() -> [(name: String, view: AnyView)] {
        let ports = PortModel.samples(), drives = DriveModel.samples(), noFile = FileModel(), sleeps = SleepModel.samples(), awake = sleeps[0].model, sounds = SoundModel.samples(), heard = sounds[0].model, calm = FocusModel(), seen = preferences(seen: true), inSettings = PanelState()
        let onPorts = PanelState()
        onPorts.showsPorts = true
        SceneView.standsStill = true
        inSettings.showsSettings = true
        var all = drives.map { ($0.name, AnyView(PanelView(model: $0.model, ports: ports[0].model, files: noFile, sleep: awake, sounds: heard, focus: calm, panel: PanelState(), preferences: seen))) }
        all += ports.map { ($0.name, AnyView(PanelView(model: drives[0].model, ports: $0.model, files: noFile, sleep: awake, sounds: heard, focus: calm, panel: onPorts, preferences: seen))) }
        all += FileModel.samples().map { ($0.name, AnyView(PanelView(model: drives[0].model, ports: ports[0].model, files: $0.model, sleep: awake, sounds: heard, focus: calm, panel: PanelState(), preferences: seen))) }
        all += sleeps.map { ($0.name, AnyView(PanelView(model: drives[0].model, ports: ports[0].model, files: noFile, sleep: $0.model, sounds: heard, focus: calm, panel: PanelState(), preferences: seen))) }
        all += sounds.map { ($0.name, AnyView(PanelView(model: drives[0].model, ports: ports[0].model, files: noFile, sleep: awake, sounds: $0.model, focus: calm, panel: PanelState(), preferences: seen))) }
        all += FocusModel.samples().map { ($0.name, AnyView(PanelView(model: drives[0].model, ports: ports[0].model, files: noFile, sleep: awake, sounds: heard, focus: $0.model, panel: PanelState(), preferences: seen))) }
        func plain(_ panel: PanelState, _ p: Preferences) -> AnyView { AnyView(PanelView(model: drives[0].model, ports: ports[0].model, files: noFile, sleep: awake, sounds: heard, focus: calm, panel: panel, preferences: p)) }
        all.append(("welcome", plain(PanelState(), preferences(seen: false))))
        all.append(("settings", plain(inSettings, seen)))
        let asks = preferences(seen: false)
        asks.loginItem = .needsApproval
        all.append(("welcome-approval", plain(PanelState(), asks)))
        let waiting = preferences(seen: true)
        waiting.loginItem = .needsApproval
        all.append(("settings-approval", plain(inSettings, waiting)))
        let moods = HStack(spacing: 0) { ForEach(Mood.allCases, id: \.self) { m in VStack { PlunkFigure(pose: .rest(m)).scaleEffect(0.8).frame(width: 130, height: 110); Text(String(describing: m)).font(Theme.detail) } } }
        all.append(("plunk", AnyView(moods.padding(20))))
        let icons = HStack(alignment: .bottom, spacing: 20) { ForEach([1, 2, 6], id: \.self) { n in Image(nsImage: StatusItemController.plunk()).resizable().scaledToFit().frame(height: 17 * CGFloat(n)) } }
        all.append(("menu-bar", AnyView(icons.padding(20))))
        let unfoldedDetails = PanelState()
        unfoldedDetails.showsDetails = true
        all.append(("details", AnyView(PanelView(model: drives.first { $0.name == "blocked" }!.model, ports: ports[0].model, files: noFile, sleep: awake, sounds: heard, focus: calm, panel: unfoldedDetails, preferences: seen))))
        let nothing = SleepModel.samples().first { $0.name == "sleep-none" }!.model, quiet = SoundModel.samples().first { $0.name == "sound-none" }!.model, noPorts = PortModel.samples().first { $0.name == "ports-empty" }!.model
        all.append(("idle-nothing", AnyView(PanelView(model: drives.first { $0.name == "idle-empty" }!.model, ports: noPorts, files: noFile, sleep: nothing, sounds: quiet, focus: calm, panel: PanelState(), preferences: seen))))
        let over = PanelState()
        over.isOver = true
        for sample in drives {
            if sample.name == "idle" { all.append(("idle-dragging", AnyView(PanelView(model: sample.model, ports: ports[0].model, files: noFile, sleep: awake, sounds: heard, focus: calm, panel: over, preferences: seen)))) }
            if case .waiting(_, let blocker, .canForce) = sample.model.state {
                let asks = PanelState()
                asks.askAboutForce(blocker, afterDelay: false)
                all.append(("force-question", AnyView(PanelView(model: sample.model, ports: ports[0].model, files: noFile, sleep: awake, sounds: heard, focus: calm, panel: asks, preferences: seen))))
            }
        }
        return all
    }

    /// The window itself, as it opens, and again after its content grew.
    private static func writeRealWindow(to folder: URL) async {
        // With the sizes that a user could have dragged the window to.
        for (name, size, width, height) in [("idle", "", Theme.width, nil), ("idle", "-low", 320, 360), ("idle", "-large", 560, 760), ("blocked-many", "", Theme.width, nil), ("blocked-many", "-large", 600, 800), ("blocked-lots", "", Theme.width, nil), ("blocked-lots", "-tall", 420, 720), ("blocked-lots", "-tallest", 420, 5000)] as [(String, String, CGFloat, CGFloat?)] {
            guard let model = DriveModel.samples().first(where: { $0.name == name })?.model else { continue }
            let chosen = preferences(seen: true)
            (chosen.width, chosen.startHeight, chosen.cardHeight) = (width, height, height)
            let controller = PanelController(model: model, ports: PortModel.samples()[0].model, files: FileModel(), sleep: SleepModel.samples()[0].model, sounds: SoundModel.samples()[0].model, focus: FocusModel(), preferences: chosen)
            let window = controller.windowForSnapshots
            window.makeKeyAndOrderFront(nil)
            try? await Task.sleep(for: .milliseconds(400))
            print("real window, \(name)\(size): \(window.frame.size), lowest \(window.minSize.height)")
            if let view = window.contentView?.superview, let image = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                view.cacheDisplay(in: view.bounds, to: image)
                try? image.representation(using: .png, properties: [:])?.write(to: folder.appendingPathComponent("window-\(name)\(size).png"))
            }
            controller.close()
        }
    }

    /// `--film <folder>` records the real window while a drive comes free, to look at the motion frame by frame.
    static func film(to folder: URL) {
        Task {
            let samples = DriveModel.samples(), model = samples[0].model
            @MainActor func state(_ name: String) -> DriveState { samples.first { $0.name == name }!.model.state }
            let controller = PanelController(model: model, ports: PortModel.samples()[0].model, files: FileModel(), sleep: SleepModel.samples()[0].model, sounds: SoundModel.samples()[0].model, focus: FocusModel(), preferences: preferences(seen: true))
            let window = controller.windowForSnapshots, start = ProcessInfo.processInfo.systemUptime
            window.orderFrontRegardless()
            var steps: [(Double, @MainActor () -> Void)] = [(0.8, { model.pretend(state("inspecting")) }), (2, { model.pretend(state("blocked")) }), (3.5, { model.pretend(state("waiting")) }), (5.8, { model.pretend(state("done")) }), (7.5, { model.pretend(.idle) })]
            var log = "", n = 0
            while true {
                let now = ProcessInfo.processInfo.systemUptime - start
                if now > 9 { break }
                if let step = steps.first, now >= step.0 { step.1(); steps.removeFirst() }
                if let view = window.contentView?.superview, let image = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                    view.cacheDisplay(in: view.bounds, to: image)
                    try? image.representation(using: .jpeg, properties: [:])?.write(to: folder.appendingPathComponent(String(format: "%04d.jpg", n)))
                    log += "\(n) \(String(format: "%.3f", now)) \(window.frame.height) \(window.frame.maxY)\n"
                    n += 1
                }
                try? await Task.sleep(for: .milliseconds(12))
            }
            try? log.write(to: folder.appendingPathComponent("log.txt"), atomically: true, encoding: .utf8)
            UserDefaults.standard.removePersistentDomain(forName: suite)
            NSApp.terminate(nil)
        }
    }

    static func write(to folder: URL) {
        Task {
            let few = ["idle", "blocked", "ports", "settings", "force-question"] // with Increase Contrast
            let only = CommandLine.arguments.firstIndex(of: "--only").map { CommandLine.arguments[$0 + 1] }
            for (mode, name) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua), ("light-contrast", .aqua), ("dark-contrast", .darkAqua)] where only == nil || mode.hasPrefix(only!) {
                for sample in screens() where !mode.hasSuffix("contrast") || few.contains(sample.name) {
                    let host = NSHostingView(rootView: sample.view.background(Color(nsColor: .windowBackgroundColor)).environment(\._colorSchemeContrast, mode.hasSuffix("contrast") ? .increased : .standard))
                    let window = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize), styleMask: .borderless, backing: .buffered, defer: false)
                    window.appearance = NSAppearance(named: name)
                    window.contentView = host
                    host.layoutSubtreeIfNeeded()
                    try? await Task.sleep(for: .milliseconds(20))
                    guard let image = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { continue }
                    host.cacheDisplay(in: host.bounds, to: image)
                    try? image.representation(using: .png, properties: [:])?.write(to: folder.appendingPathComponent("\(sample.name)-\(mode).png"))
                }
            }
            if only == nil || only == "windows" { await writeRealWindow(to: folder) }
            UserDefaults.standard.removePersistentDomain(forName: suite)
            NSApp.terminate(nil)
        }
    }
}
#endif
