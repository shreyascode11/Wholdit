import Foundation
import WholditKit

/// What the picture on top of a card shows. Only things that are known: without a holder there is no icon for one.
struct SceneSpec: Hashable {
    enum Stuck: Hashable {
        /// `nil` is the drive that was shown before. Once it's out, macOS has no icon for it any more.
        case drive(URL?), item(URL), trash, mac, speaker, port(UInt16?)
        /// The Mac with its light on. `nil` when the light is off.
        case sensor(Sensor?)
        /// A key of the keyboard. It is down while it is stuck.
        case key(isDown: Bool)
        /// The internet.
        case wifi
        /// The Mac at hard work, or a hot one.
        case warmMac
    }
    enum Holder: Hashable { case app(String), terminal, system, lock, hand }

    var stuck: Stuck?
    var holder: Holder?
    /// How many more there are than the one that is drawn.
    var more = 0
    var mood: Mood = .idle

    init(_ stuck: Stuck? = nil, holder: Holder? = nil, mood: Mood = .idle) { self.stuck = stuck; self.holder = holder; self.mood = mood }
    init(_ stuck: Stuck, _ blockers: [Blocker], mood: Mood) {
        self.init(stuck, holder: blockers.first.flatMap(Self.holder), mood: mood)
        if holder != nil { more = blockers.count - 1 }
    }

    static func holder(_ b: Blocker) -> Holder? {
        switch b.kind {
        case .app: b.bundlePath.map { .app($0) }
        case .system: .system
        case .shell, .devTool, .unknown: .terminal
        }
    }
    static func holder(_ f: Finding) -> Holder? {
        if let b = f.blocker { return holder(b) }
        return switch f.reason {
        case .locked, .lockedByOther, .folderLocked: .lock
        case .noPermission, .noPermissionInside, .ownedByOther, .accessRule: .hand
        case .protectedBySystem: .system
        case .missing, .notAllowed, .readOnlyVolume, .openAsDisk, .heldBy: nil
        }
    }
    static func file(_ url: URL, _ findings: [Finding] = [], mood: Mood) -> SceneSpec {
        var spec = SceneSpec(Trash.isTrash(url) ? .trash : .item(url), holder: findings.lazy.compactMap(holder).first, mood: mood)
        if spec.holder != nil { spec.more = findings.count - 1 }
        return spec
    }
}
