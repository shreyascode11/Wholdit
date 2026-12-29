import AppKit
import Foundation
import Testing
@testable import WholditKit

/// WhatsApp, 29 December 2026: asked to quit, it went to the background at once and closed 35 seconds later.
/// Until then it looked like a helper, so asking again and forcing were both refused.
@Suite struct ClosingAppTests {
    let whatsApp = BackgroundedApp(bundlePath: "/Applications/WhatsApp.app", executable: "/Applications/WhatsApp.app/Contents/MacOS/WhatsApp",
                                   mainProgram: "/Applications/WhatsApp.app/Contents/MacOS/WhatsApp", wasOpened: true, isReady: true, isMeantForBackground: false)

    @Test func anAppThatWentToTheBackgroundIsStillThatApp() { #expect(whatsApp.isWholeApp) }

    @Test func helpersStayHelpers() {
        func with(_ change: (inout BackgroundedApp) -> Void) -> Bool { var app = whatsApp; change(&app); return app.isWholeApp }
        #expect(!with { $0.wasOpened = false })
        #expect(!with { $0.isReady = false })
        #expect(!with { $0.isMeantForBackground = true })
        #expect(!with { $0.executable = "/Applications/WhatsApp.app/Contents/MacOS/crash_handler" })
        #expect(!with { $0.bundlePath = "/Applications/WhatsApp.app/Contents/PlugIns/Helper.app" })
        #expect(!with { $0.bundlePath = "/Applications/WhatsApp.app/Contents/PlugIns/ServiceExtension.appex" })
        #expect(!with { $0.bundlePath = nil }); #expect(!with { $0.executable = nil }); #expect(!with { $0.mainProgram = nil })
    }
}

/// Runs only by hand, with an app made for it: one that goes to the background when it's asked to quit, and closes 16 seconds later.
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["WHOLDIT_SLOW_APP"] != nil)) struct LiveClosingAppTests {
    @Test(arguments: [false, true]) func canBeAskedAgainAndForced(force: Bool) async throws {
        let url = URL(fileURLWithPath: ProcessInfo.processInfo.environment["WHOLDIT_SLOW_APP"]!), how = NSWorkspace.OpenConfiguration()
        how.activates = false; how.createsNewApplicationInstance = true
        let pid = try await NSWorkspace.shared.openApplication(at: url, configuration: how).processIdentifier
        try await Task.sleep(for: .milliseconds(1500))
        let id = try #require(SystemProcesses().snapshot(of: pid)?.identity), first = ProcessActions()
        try await first.askToQuit(id)
        try await Task.sleep(for: .seconds(2))
        #expect(NSRunningApplication(processIdentifier: pid)?.activationPolicy == .prohibited)
        #expect(ProcessResolver().resolve(pid)?.quitTarget == id)
        try await first.askToQuit(id)
        try await ProcessActions().askToQuit(id) // from another screen
        if force {
            #expect(await !first.waitForExit(id, timeout: .milliseconds(8500)))
            try await first.forceQuit(id, userConfirmed: true)
        }
        #expect(await first.waitForExit(id, timeout: .seconds(force ? 2 : 20)))
    }
}
