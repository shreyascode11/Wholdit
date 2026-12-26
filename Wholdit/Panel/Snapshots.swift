#if DEBUG
import SwiftUI
import WholditKit

/// `Wholdit --snapshots <folder>` draws every screen with made-up data, in light and dark.
@MainActor enum Snapshots {
    static var folder: URL? {
        guard let i = CommandLine.arguments.firstIndex(of: "--snapshots"), CommandLine.arguments.count > i + 1 else { return nil }
        return URL(fileURLWithPath: CommandLine.arguments[i + 1])
    }

    private static func screens() -> [(name: String, view: AnyView)] {
        var all = DriveModel.samples().map { ($0.name, AnyView(PanelView(model: $0.model, hover: HoverState()).padding(.top, 28))) }
        let over = HoverState()
        over.isOver = true
        for sample in DriveModel.samples() {
            if sample.name == "idle" { all.append(("idle-dragging", AnyView(PanelView(model: sample.model, hover: over)))) }
            if case .waiting(_, let blocker, .canForce) = sample.model.state {
                let card = VStack(alignment: .leading, spacing: Theme.gap) { WaitingCard(model: sample.model, blocker: blocker, stage: .canForce, asksAboutForce: true) }
                all.append(("force-question", AnyView(card.font(Theme.body).padding(Theme.padding).frame(width: Theme.width))))
            }
        }
        return all
    }

    /// The window itself, as it opens, and again after its content grew.
    private static func writeRealWindow(to folder: URL) async {
        for name in ["idle", "blocked-many"] {
            guard let model = DriveModel.samples().first(where: { $0.name == name })?.model else { continue }
            let controller = PanelController(model: model)
            let window = controller.windowForSnapshots
            window.makeKeyAndOrderFront(nil)
            try? await Task.sleep(for: .milliseconds(400))
            print("real window, \(name): \(window.frame.size), content wants \(window.contentView?.fittingSize ?? .zero)")
            if let view = window.contentView?.superview, let image = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                view.cacheDisplay(in: view.bounds, to: image)
                try? image.representation(using: .png, properties: [:])?.write(to: folder.appendingPathComponent("window-\(name).png"))
            }
            controller.close()
        }
    }

    static func write(to folder: URL) {
        Task {
            for (mode, name) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
                for sample in screens() {
                    let host = NSHostingView(rootView: sample.view.background(Color(nsColor: .windowBackgroundColor)))
                    let window = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize), styleMask: .borderless, backing: .buffered, defer: false)
                    window.appearance = NSAppearance(named: name)
                    window.contentView = host
                    host.layoutSubtreeIfNeeded()
                    try? await Task.sleep(for: .milliseconds(50))
                    guard let image = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { continue }
                    host.cacheDisplay(in: host.bounds, to: image)
                    try? image.representation(using: .png, properties: [:])?.write(to: folder.appendingPathComponent("\(sample.name)-\(mode).png"))
                }
            }
            await writeRealWindow(to: folder)
            NSApp.terminate(nil)
        }
    }
}
#endif
