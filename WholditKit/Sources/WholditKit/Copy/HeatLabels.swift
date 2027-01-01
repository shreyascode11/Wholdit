import Foundation

/// "Hot or Loud…". Wholdit measures the processor. It never says that the fans are loud, or that an app heats the Mac.
extension Labels {
    public static let checkHeat = "Hot or Loud…"

    /// In the list.
    public static func heatName(_ u: HeatUse) -> String { appName(u.blocker, u.service) }
    static func appName(_ b: Blocker?, _ service: HeatService?) -> String {
        switch service {
        case .screen: "Your screen"
        case .spotlight: "Spotlight"
        case .photos: "Photos, in the background"
        case .timeMachine: "Time Machine"
        case .core: "macOS itself"
        case nil: b.map { Sentences.clean($0.displayName) } ?? "Something that has closed"
        }
    }
    public static func heatRowDetail(_ u: HeatUse) -> String {
        let words = heatShare(u.share)
        return words.prefix(1).uppercased() + words.dropFirst() + " of the processor"
    }
    /// Of the whole Mac. Never in percent, because Activity Monitor counts one core as 100.
    static func heatShare(_ share: Double) -> String {
        switch share {
        case ..<0.075: "a small part"
        case ..<0.15: "about a tenth"
        case ..<0.225: "about a fifth"
        case ..<0.29: "about a quarter"
        case ..<0.42: "about a third"
        case ..<0.58: "about half"
        case ..<0.71: "about two thirds"
        case ..<0.87: "about three quarters"
        default: "almost all"
        }
    }

    private static let hardest = "working your Mac the hardest"
    /// What macOS does, in plain words.
    private static func heatDoing(_ u: HeatUse, _ isOld: Bool) -> String? {
        let verb = isOld ? "was" : "is"
        return switch u.service {
        case .screen: "macOS \(verb) drawing your screen"
        case .spotlight: "Spotlight \(verb) indexing your files"
        case .photos: "Photos \(verb) looking through your pictures"
        case .timeMachine: "Time Machine \(verb) backing up"
        case .core, nil: nil
        }
    }
    public static func heatHeadline(_ s: HeatState) -> String {
        switch s {
        case .idle, .measuring: "Watching for 5 seconds…"
        case .shown(let r, let picked?, _): heatDoing(picked, r.isOld) ?? "\(heatName(picked)) \(picked.isBusy ? r.isOld ? "was" : "is" : r.isOld ? "wasn't" : "isn't") working \(picked.isBusy ? "your Mac" : "hard")"
        case .shown(let r, nil, _): heatHeadline(r)
        case .waiting(_, _, let b, _): waitingHeadline(b)
        case .released(let name, _): sleepReleasedHeadline(name)
        }
    }
    private static func heatHeadline(_ r: HeatReport) -> String {
        switch r.verdict {
        case .failed: return "I couldn't measure your Mac"
        case .hidden: return "I can't see what \(r.isOld ? "was" : "is") working your Mac"
        case .quiet: return r.isOld ? "Your Mac wasn't working hard" : r.warmth == .hot ? "Your Mac is hot, but it isn't working hard" : "Your Mac isn't working hard"
        case .spread: return "Several things \(r.isOld ? "were" : "are") working at once"
        case .pair: return "\(heatName(r.uses[0])) and \(heatName(r.uses[1])) \(r.isOld ? "were" : "are") \(hardest)"
        case .leader:
            let first = r.uses[0]
            return heatDoing(first, r.isOld) ?? (first.blocker == nil ? "Something has just closed" : "\(heatName(first)) \(r.isOld ? "was \(hardest)" : "is \(hardest) right now")")
        }
    }

    public static func heatLine(_ s: HeatState) -> String? {
        switch s {
        case .idle, .measuring(after: nil): "I'm looking at how busy each app keeps your Mac's processor."
        case .measuring(let use?): "\(sleepReleasedHeadline(use.blocker?.displayName ?? "")). Now I'll check your Mac again."
        case .shown(let r, let picked?, _): heatExplain(picked, r.isOld)
        case .shown(let r, nil, _): heatLine(r)
        case .waiting(_, _, let b, let stage): waitingForHeat(b, stage)
        case .released(_, let r):
            switch r.verdict {
            case .failed: "I couldn't check what else is working your Mac."
            case .quiet: "Your Mac isn't working hard any more. It may need a moment to cool down."
            default: "\(heatHeadline(r))."
            }
        }
    }
    private static func heatLine(_ r: HeatReport) -> String {
        let when = r.isOld ? " a moment ago" : " right now"
        switch r.verdict {
        case .failed: return "macOS didn't give me a clear answer. That can happen when your Mac went to sleep in between."
        case .hidden: return "A lot of the work is done by programs that aren't in the list, and macOS doesn't show me which. That happens when many of them start and close quickly, like in a big build."
        case .quiet: return r.warmth == .hot && !r.isOld ? "It may still be cooling down. Or the graphics chip is busy, which I can't see." : "If it feels hot, it may still be cooling down. Or the graphics chip is busy, which I can't see."
        case .spread: return "No single one stands out. Together they \(r.isOld ? "used" : "use") \(heatShare(r.busy)) of your Mac's processor\(when)."
        case .pair: return "Together they \(r.isOld ? "used" : "use") \(heatShare(r.uses[0].share + r.uses[1].share)) of your Mac's processor\(when)."
        case .leader: return heatExplain(r.uses[0], r.isOld)
        }
    }
    private static func heatExplain(_ u: HeatUse, _ isOld: Bool) -> String {
        if u.service == nil, u.blocker != nil, u.cores < HeatReport.tiny { return "It hardly \(isOld ? "used" : "uses") your Mac's processor\(isOld ? " a moment ago" : " right now")." }
        let amount = "\(heatShare(u.share)) of your Mac's processor"
        guard let b = u.blocker else { return "It was using \(amount), and closed before I could name it." }
        let more: String? = switch u.service {
        case .screen: "It's part of macOS, so I leave it alone. An app that draws a lot can be the reason, and macOS doesn't say which."
        case .core: "It's part of macOS. It slows other apps down when your Mac is hot, so it can be a sign of the heat and not the cause."
        case .spotlight, .photos, .timeMachine: "It's part of macOS, so I leave it alone."
        case nil:
            leftAlone(b)
        }
        return ["It\(isOld ? " was" : "'s") using \(amount)\(isOld ? ", a moment ago" : "").", more].compactMap { $0 }.joined(separator: " ")
    }
    /// Why there is no Quit button. `nil` when there is one.
    static func leftAlone(_ b: Blocker) -> String? {
        switch b.kind {
        case .system: "It's part of macOS, so I leave it alone."
        case .app: b.quitTarget == nil ? "I can't quit it safely, so close it yourself." : nil
        case .shell, .devTool, .unknown: "It's a tool and not a normal app, so I leave it alone.\(b.host.map { " It was started from \(Sentences.clean($0.name))." } ?? "")"
        }
    }
    /// What macOS says about the temperature, when the headline doesn't say it already.
    public static func heatNote(_ r: HeatReport) -> String? { r.warmth == .hot && r.isReliable && r.verdict != .quiet && !r.isOld ? "macOS says that your Mac is hot." : nil }
    static func waitingForHeat(_ b: Blocker, _ stage: WaitStage) -> String { stage == .asked ? "Then I'll check your Mac again." : b.kind == .app ? waiting(b, stage) : "\(Sentences.clean(b.displayName)) hasn't closed yet." }

    public static func announcement(_ s: HeatState) -> String? {
        switch s {
        case .idle: return nil
        case .measuring: return heatHeadline(s)
        case .waiting(_, _, let b, let stage): return stage == .asked ? waitingHeadline(b) : waitingForHeat(b, stage)
        case .shown(var r, let picked, let note):
            r.isOld = false // not again when it has only become older
            let now = HeatState.shown(r, picked, note: note)
            return [note, heatHeadline(now), heatNote(r), heatLine(now)].compactMap { $0 }.joined(separator: " ").replacingOccurrences(of: "  ", with: " ")
        case .released: return [heatHeadline(s), heatLine(s)].compactMap { $0 }.joined(separator: ". ")
        }
    }
}
