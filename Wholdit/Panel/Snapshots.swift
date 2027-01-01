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

    static let suite = "wholdit.snapshots.\(ProcessInfo.processInfo.processIdentifier)"
    /// Never touches the real settings.
    static func preferences(seen: Bool) -> Preferences {
        let p = Preferences(store: UserDefaults(suiteName: suite)!)
        p.hasSeenWelcome = seen
        return p
    }

    private static func screens() -> [(name: String, view: AnyView)] {
        let ports = PortModel.samples(), drives = DriveModel.samples(), noFile = FileModel(), sleeps = SleepModel.samples(), awake = sleeps[0].model, sounds = SoundModel.samples(), heard = sounds[0].model, calm = FocusModel(), updates = UpdateModel.samples(), newest = updates[0].model, seen = preferences(seen: true), inSettings = PanelState()
        let onPorts = PanelState()
        onPorts.showsPorts = true
        SceneView.standsStill = true
        inSettings.showsSettings = true
        var all = drives.map { ($0.name, AnyView(PanelView(model: $0.model, ports: ports[0].model, files: noFile, sleep: awake, sounds: heard, focus: calm, panel: PanelState(), preferences: seen, update: newest))) }
        all += ports.map { ($0.name, AnyView(PanelView(model: drives[0].model, ports: $0.model, files: noFile, sleep: awake, sounds: heard, focus: calm, panel: onPorts, preferences: seen, update: newest))) }
        all += FileModel.samples().map { ($0.name, AnyView(PanelView(model: drives[0].model, ports: ports[0].model, files: $0.model, sleep: awake, sounds: heard, focus: calm, panel: PanelState(), preferences: seen, update: newest))) }
        all += sleeps.map { ($0.name, AnyView(PanelView(model: drives[0].model, ports: ports[0].model, files: noFile, sleep: $0.model, sounds: heard, focus: calm, panel: PanelState(), preferences: seen, update: newest))) }
        all += sounds.map { ($0.name, AnyView(PanelView(model: drives[0].model, ports: ports[0].model, files: noFile, sleep: awake, sounds: $0.model, focus: calm, panel: PanelState(), preferences: seen, update: newest))) }
        all += FocusModel.samples().map { ($0.name, AnyView(PanelView(model: drives[0].model, ports: ports[0].model, files: noFile, sleep: awake, sounds: heard, focus: $0.model, panel: PanelState(), preferences: seen, update: newest))) }
        all += FormatModel.samples().map { ($0.name, AnyView(PanelView(model: drives[0].model, ports: ports[0].model, files: noFile, sleep: awake, sounds: heard, focus: calm, panel: PanelState(), preferences: seen, update: newest, format: $0.model))) }
        for sample in HiddenModel.samples() {
            func shot(_ name: String, _ panel: PanelState) { all.append((name, AnyView(PanelView(model: drives[0].model, ports: ports[0].model, files: noFile, sleep: awake, sounds: heard, focus: calm, panel: panel, preferences: seen, update: newest, hidden: sample.model)))) }
            let onHidden = PanelState(); onHidden.showsHidden = true
            shot(sample.name, onHidden)
            if ["hidden-list", "hidden-failed", "hidden-ended"].contains(sample.name) { shot("idle-\(sample.name)", PanelState()) }
        }
        for sample in SensorModel.samples() {
            func shot(_ name: String, _ panel: PanelState) { all.append((name, AnyView(PanelView(model: drives[0].model, ports: ports[0].model, files: noFile, sleep: awake, sounds: heard, focus: calm, panel: panel, preferences: seen, update: newest, sensors: sample.model)))) }
            let onSensors = PanelState(); onSensors.showsSensors = true
            shot(sample.name, onSensors)
            if ["sensor-list", "sensor-many", "sensor-nobody-says"].contains(sample.name) { shot("idle-\(sample.name)", PanelState()) }
        }
        for sample in ShortcutModel.samples() {
            all.append((sample.name, AnyView(PanelView(model: drives[0].model, ports: ports[0].model, files: noFile, sleep: awake, sounds: heard, focus: calm, panel: PanelState(), preferences: seen, update: newest, shortcuts: sample.model))))
        }
        for sample in NetModel.samples() {
            all.append((sample.name, AnyView(PanelView(model: drives[0].model, ports: ports[0].model, files: noFile, sleep: awake, sounds: heard, focus: calm, panel: PanelState(), preferences: seen, update: newest, net: sample.model))))
        }
        for sample in HeatModel.samples() {
            all.append((sample.name, AnyView(PanelView(model: drives[0].model, ports: ports[0].model, files: noFile, sleep: awake, sounds: heard, focus: calm, panel: PanelState(), preferences: seen, update: newest, heat: sample.model))))
        }
        for sample in MemoryModel.samples() {
            all.append((sample.name, AnyView(PanelView(model: drives[0].model, ports: ports[0].model, files: noFile, sleep: awake, sounds: heard, focus: calm, panel: PanelState(), preferences: seen, update: newest, memory: sample.model))))
        }
        let hiddenCopy = FormatModel.samples().first { $0.name == "format-copying" }!.model
        hiddenCopy.hide()
        all.append(("idle-copying", AnyView(PanelView(model: drives[0].model, ports: ports[0].model, files: noFile, sleep: awake, sounds: heard, focus: calm, panel: PanelState(), preferences: seen, update: newest, format: hiddenCopy))))
        func plain(_ panel: PanelState, _ p: Preferences) -> AnyView { AnyView(PanelView(model: drives[0].model, ports: ports[0].model, files: noFile, sleep: awake, sounds: heard, focus: calm, panel: panel, preferences: p, update: newest)) }
        func tour(_ name: String, _ state: TourState, _ p: Preferences? = nil) { all.append(("tour-\(name)", AnyView(TourView(tour: state, preferences: p ?? seen, panel: PanelState())))) }
        for step in TourStep.allCases where step != .more { tour("\(step.rawValue + 1)-\(step)", TourState(step)) }
        tour("2-pulling", TourState(.pull, pull: .pulling)); tour("2-free", TourState(.pull, pull: .free))
        for topic in TourTopic.allCases { tour("4-\(topic)", TourState(.more, topic: topic)) }
        all.append(("settings", plain(inSettings, seen)))
        for sample in updates.dropFirst() {
            for (place, panel) in [("settings", inSettings), ("idle", PanelState())] where place == "settings" || sample.model.available != nil {
                all.append(("\(place)-\(sample.name)", AnyView(PanelView(model: drives[0].model, ports: ports[0].model, files: noFile, sleep: awake, sounds: heard, focus: calm, panel: panel, preferences: seen, update: sample.model))))
            }
        }
        let asks = preferences(seen: false)
        asks.loginItem = .needsApproval
        tour("5-approval", TourState(.ready), asks)
        let failed = TourState(.ready)
        failed.practiceFailed = true
        tour("5-failed", failed)
        let noIcon = TourState(.ready); noIcon.isIconHidden = true
        tour("5-hidden", noIcon)
        let waiting = preferences(seen: true)
        waiting.loginItem = .needsApproval
        all.append(("settings-approval", plain(inSettings, waiting)))
        // macOS 12 lets nobody but the user add an app there.
        let byHand = preferences(seen: true), new = preferences(seen: false)
        (byHand.loginItem, new.loginItem) = (.byHand, .byHand)
        all.append(("settings-by-hand", plain(inSettings, byHand)))
        tour("5-by-hand", TourState(.ready), new)
        let moods = HStack(spacing: 0) { ForEach(Mood.allCases, id: \.self) { m in VStack { PlunkFigure(pose: .rest(m)).scaleEffect(0.8).frame(width: 130, height: 110); Text(String(describing: m)).font(Theme.detail) } } }
        all.append(("plunk", AnyView(moods.padding(20))))
        let icons = HStack(alignment: .bottom, spacing: 20) { ForEach([1, 2, 6], id: \.self) { n in Image(nsImage: StatusItemController.plunk()).resizable().scaledToFit().frame(height: 17 * CGFloat(n)) } }
        all.append(("menu-bar", AnyView(icons.padding(20))))
        let unfoldedDetails = PanelState()
        unfoldedDetails.showsDetails = true
        all.append(("details", AnyView(PanelView(model: drives.first { $0.name == "blocked" }!.model, ports: ports[0].model, files: noFile, sleep: awake, sounds: heard, focus: calm, panel: unfoldedDetails, preferences: seen, update: newest))))
        let nothing = SleepModel.samples().first { $0.name == "sleep-none" }!.model, quiet = SoundModel.samples().first { $0.name == "sound-none" }!.model, noPorts = PortModel.samples().first { $0.name == "ports-empty" }!.model
        all.append(("idle-nothing", AnyView(PanelView(model: drives.first { $0.name == "idle-empty" }!.model, ports: noPorts, files: noFile, sleep: nothing, sounds: quiet, focus: calm, panel: PanelState(), preferences: seen, update: newest))))
        let onProblems = PanelState(); onProblems.showsProblems = true
        all.append(("problems", plain(onProblems, seen)))
        let over = PanelState()
        over.isOver = true
        for sample in drives {
            if sample.name == "idle" { all.append(("idle-dragging", AnyView(PanelView(model: sample.model, ports: ports[0].model, files: noFile, sleep: awake, sounds: heard, focus: calm, panel: over, preferences: seen, update: newest)))) }
            if case .waiting(_, let blocker, .canForce) = sample.model.state {
                let asks = PanelState()
                asks.askAboutForce(blocker, afterDelay: false)
                all.append(("force-question", AnyView(PanelView(model: sample.model, ports: ports[0].model, files: noFile, sleep: awake, sounds: heard, focus: calm, panel: asks, preferences: seen, update: newest))))
            }
        }
        return all
    }

    /// The window itself, as it opens, and again after its content grew.
    private static func writeRealWindow(to folder: URL) async {
        // With the sizes that a user could have dragged the window to.
        let updates = UpdateModel.samples()
        for (name, size, width, height) in [("idle", "", Theme.width, nil), ("idle", "-low", 320, 360), ("idle", "-large", 560, 760), ("blocked-many", "", Theme.width, nil), ("blocked-many", "-large", 600, 800), ("blocked-lots", "", Theme.width, nil), ("blocked-lots", "-tall", 420, 720), ("blocked-lots", "-tallest", 420, 5000)] as [(String, String, CGFloat, CGFloat?)] {
            guard let model = DriveModel.samples().first(where: { $0.name == name })?.model else { continue }
            let chosen = preferences(seen: true)
            (chosen.width, chosen.startHeight, chosen.cardHeight) = (width, height, height)
            let controller = PanelController(model: model, ports: PortModel.samples()[0].model, files: FileModel(), sleep: SleepModel.samples()[0].model, sounds: SoundModel.samples()[0].model, focus: FocusModel(), preferences: chosen, update: updates[0].model)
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

    static func write(to folder: URL) {
        Task {
            let few = ["memory-high", "memory-fine-swap", "heat-leader", "heat-hot", "net-leader", "net-both", "shortcut-stuck", "shortcut-unnamed", "idle", "tour-3-ways", "blocked", "ports", "settings", "force-question"] // with Increase Contrast
            let only = CommandLine.arguments.firstIndex(of: "--only").map { CommandLine.arguments[$0 + 1] }
            for (mode, name) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua), ("light-contrast", .aqua), ("dark-contrast", .darkAqua)] where only == nil || mode.hasPrefix(only!) {
                for sample in screens() where !mode.hasSuffix("contrast") || few.contains(sample.name) {
                    FileHandle.standardError.write(Data("\(sample.name)-\(mode)\n".utf8)) // so that a screen that hangs can be named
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
