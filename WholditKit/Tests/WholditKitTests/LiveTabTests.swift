import Foundation
import Testing
@testable import WholditKit

/// Runs only by hand, against a separate copy of a browser that the tester started for this. Everything here acts on that process ID alone.
@Suite(.enabled(if: ProcessInfo.processInfo.environment["WHOLDIT_BROWSER"] != nil)) struct LiveTabTests {
    @Test func tabsOfTheTestBrowser() async throws {
        let e = ProcessInfo.processInfo.environment
        let pid = try #require(pid_t(e["WHOLDIT_BROWSER"] ?? "")), browser = try #require(SystemProcesses().snapshot(of: pid)?.identity)
        let tabs = BrowserTabs(), action = e["WHOLDIT_ACTION"] ?? "list", title = e["WHOLDIT_TAB"] ?? "-"
        try #require(tabs.isAllowed)
        let clock = ContinuousClock(), begin = clock.now, playing = await tabs.playing(in: browser)
        print("LIVE", playing.map { "\($0.title)\($0.isPinned ? ", pinned" : "")\($0.canMute ? "" : ", no mute")" }, "in", clock.now - begin)
        guard action != "list" else { return }
        if action == "quit" {
            let actions = ProcessActions()
            try await actions.askToQuit(browser)
            return print("LIVE quit", await actions.waitForExit(browser, timeout: .seconds(8)))
        }
        let tab = try #require(playing.first { $0.title == title }), start = clock.now
        let result = switch action {
        case "mute": await tabs.mute(tab)
        case "close": await tabs.close(tab)
        default: false // no play key: macOS may give it to the tester's own player
        }
        print("LIVE", action, result, "after", clock.now - start, "left", await tabs.playing(in: browser).map(\.title))
    }
}
