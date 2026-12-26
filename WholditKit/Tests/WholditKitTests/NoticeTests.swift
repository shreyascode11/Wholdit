import Foundation
import os
import Testing
@testable import WholditKit

/// Ejects that were started somewhere else, such as in Finder.
@Suite(.timeLimit(.minutes(1))) @MainActor struct NoticeTests {
    final class Shown { var count = 0 }
    let row = OpenFileProcess(pid: 50, command: "VLC", user: "user", files: [OpenFile(descriptor: .open("3"), access: "r", name: "/Volumes/USB/lecture.mp4")])
    let usb = drive("USB")

    func make(_ disks: FakeDisks, rows: [OpenFileProcess], quitter: FakeQuitter = FakeQuitter(), quiet: Duration = .seconds(30)) -> (DriveModel, Shown) {
        let vlc = "/Applications/VLC.app"
        let resolver = ProcessResolver(processes: FakeProcesses([snap("\(vlc)/Contents/MacOS/VLC", pid: 50)]),
                                       apps: FakeApps([50: AppInfo(name: "VLC", bundlePath: vlc, isRegular: true)]), guard: ProcessGuard(userID: 501, ownPID: 999))
        let m = DriveModel(disks: disks, scanner: FakeScanner(result: ScanResult(processes: rows, status: .finished)), resolver: resolver, quitter: quitter,
                           retryPause: .milliseconds(1), settle: .milliseconds(20), quiet: quiet, retryGap: .milliseconds(400))
        let shown = Shown()
        m.onNoticed = { shown.count += 1 }
        return (m, shown)
    }
    func pause(_ ms: Int = 120) async throws { try await Task.sleep(for: .milliseconds(ms)) }
    func settle(_ m: DriveModel, until done: (DriveState) -> Bool) async throws {
        for _ in 0..<600 { if done(m.state) { return }; try await Task.sleep(for: .milliseconds(5)) }
        Issue.record("stuck in \(m.state)")
    }

    @Test func failedEjectElsewhereNamesTheHolder() async throws {
        let d = FakeDisks([usb], [.ejected]); let (m, shown) = make(d, rows: [row])
        m.noticed(.asked("/Volumes/USB")); try await settle(m) { $0.problem != nil }
        #expect(m.state.problem?.blockers.map(\.displayName) == ["VLC"]); #expect(shown.count == 1)
        #expect(d.asked.isEmpty, "looking must never eject anything")
    }
    @Test func ejectThatWorkedStaysSilent() async throws {
        let d = FakeDisks([usb], [.ejected]); let (m, shown) = make(d, rows: [row])
        m.noticed(.asked("/Volumes/USB")); d.state.withLock { $0.volumes = [] }
        try await pause(); #expect(m.state.isIdle); #expect(shown.count == 0)
    }
    /// Finder asks again every two seconds while its own message is open.
    @Test func retriesDontBringBackAWindowThatWasClosed() async throws {
        let (m, shown) = make(FakeDisks([usb], [.ejected]), rows: [row], quiet: .milliseconds(1500))
        m.noticed(.asked("/Volumes/USB")); try await settle(m) { $0.problem != nil }
        m.reset()
        for _ in 0..<5 { m.noticed(.asked("/Volumes/USB")); try await pause(60) }
        #expect(m.state.isIdle); #expect(shown.count == 1)
        try await pause(1600)
        m.noticed(.asked("/Volumes/USB")); try await settle(m) { $0.problem != nil } // a new try, much later
        #expect(shown.count == 2)
    }
    /// One request may still be busy. A second one proves that the first has failed.
    @Test func unknownHolderIsOnlyReportedAfterASecondTry() async throws {
        let (m, shown) = make(FakeDisks([usb, drive("Backup")], [.ejected]), rows: [])
        m.noticed(.asked("/Volumes/USB")); m.noticed(.asked("/Volumes/Backup")); try await pause(); #expect(m.state.isIdle)
        m.noticed(.asked("/Volumes/USB")); try await settle(m) { $0.problem != nil }
        #expect(m.state.problem?.completeness == .blockedButUnknown); #expect(shown.count == 1)
    }
    @Test func startupDiskAndHiddenVolumesAreIgnored() async throws {
        let root = drive("Macintosh HD", disk: "disk0", isInternal: true, isRoot: true), hidden = drive("Hidden", isVisible: false)
        let (m, shown) = make(FakeDisks([root, hidden], [.ejected]), rows: [row])
        for path in ["/", "/Volumes/Hidden", "/Volumes/Gone"] { m.noticed(.asked(path)); m.noticed(.asked(path)) }
        try await pause(); #expect(m.state.isIdle); #expect(shown.count == 0)
    }
    @Test func wholditsOwnEjectIsNotNews() async throws {
        let d = FakeDisks([usb], [.blocked(by: 50, volume: nil)], delay: .milliseconds(80)); let (m, shown) = make(d, rows: [row])
        m.eject(usb); try await pause(65); m.noticed(.asked("/Volumes/USB"))
        try await settle(m) { $0.problem != nil }
        try await pause(); #expect(shown.count == 0)
    }
    @Test func waitingForAnAppIsNotInterrupted() async throws {
        let (m, shown) = make(FakeDisks([usb, drive("Other", disk: "disk2")], [.ejected]), rows: [row], quitter: FakeQuitter(exitsAfterWaits: 1000))
        m.noticed(.asked("/Volumes/USB")); try await settle(m) { $0.problem != nil }
        m.quit(try #require(m.state.problem?.blockers.first)); m.noticed(.asked("/Volumes/Other")); try await pause()
        #expect(m.state.waitStage != nil); #expect(shown.count == 1)
    }
    @Test func namesTheVolumeThatIsStuckAndTheOnesThatEjectToo() async throws {
        let (m, _) = make(FakeDisks([drive("Photos"), usb], [.ejected]), rows: [row])
        m.noticed(.asked("/Volumes/Photos")); try await settle(m) { $0.problem != nil }
        #expect(m.state.problem?.stuckName == "USB"); #expect(m.state.problem?.others == ["USB"])
    }

    // MARK: Released by someone else

    @Test func closingTheAppYourselfEndsWithSafeToUnplug() async throws {
        let d = FakeDisks([usb, drive("Backup")], [.ejected]); let (m, _) = make(d, rows: [row])
        m.noticed(.asked("/Volumes/USB")); try await settle(m) { $0.problem != nil }
        d.state.withLock { $0.volumes = [drive("Backup")] }
        m.noticed(.released("/Volumes/USB")); #expect(!m.state.isDone, "the other volume is still in use")
        d.state.withLock { $0.volumes = [] }
        m.noticed(.released("/Volumes/Backup"))
        guard case .done(let names) = m.state else { Issue.record("\(m.state)"); return }
        #expect(names == ["USB", "Backup"]); #expect(d.asked.isEmpty)
    }
    @Test func finderWinningTheRaceIsNotADisconnectedDrive() async throws {
        let d = FakeDisks([usb], [.vanished], delay: .milliseconds(20)); let (m, _) = make(d, rows: [row])
        m.noticed(.asked("/Volumes/USB")); try await settle(m) { $0.problem != nil }
        m.quit(try #require(m.state.problem?.blockers.first)); try await settle(m) { $0.isBusy || $0.waitStage != nil }
        for _ in 0..<200 where d.asked.isEmpty { try await pause(1) }
        d.state.withLock { $0.volumes = [] }; m.noticed(.released("/Volumes/USB"))
        try await settle(m) { $0.isDone }
    }
    /// Otherwise macOS's own message stays on screen and keeps trying a drive that is gone.
    @Test func macOSFinishesWhenItIsAlreadyRetrying() async throws {
        let d = FakeDisks([usb], [.ejected]); let (m, _) = make(d, rows: [row])
        m.noticed(.asked("/Volumes/USB")); m.noticed(.asked("/Volumes/USB")); try await settle(m) { $0.problem != nil }
        m.noticed(.asked("/Volumes/USB")); m.quit(try #require(m.state.problem?.blockers.first))
        try await pause(150); #expect(d.asked.isEmpty, "it is macOS's turn")
        d.state.withLock { $0.volumes = [] }; m.noticed(.asked("/Volumes/USB")); m.noticed(.released("/Volumes/USB"))
        try await settle(m) { $0.isDone }; try await pause(); #expect(d.asked.isEmpty); #expect(m.state.isDone)
    }
    @Test func wholditEjectsWhenMacOSStoppedTryingOrKeepsFailing() async throws {
        for keepsTrying in [false, true] {
            let d = FakeDisks([usb], [.ejected]); let (m, _) = make(d, rows: [row])
            m.noticed(.asked("/Volumes/USB")); m.noticed(.asked("/Volumes/USB")); try await settle(m) { $0.problem != nil }
            m.noticed(.asked("/Volumes/USB")); m.quit(try #require(m.state.problem?.blockers.first))
            if keepsTrying { for _ in 0..<3 { try await pause(60); m.noticed(.asked("/Volumes/USB")) } }
            try await settle(m) { $0.isDone }; #expect(d.asked == ["USB"])
        }
    }
    @Test func aSingleRequestIsNotWaitedFor() async throws {
        let d = FakeDisks([usb], [.ejected]); let (m, _) = make(d, rows: [row])
        m.noticed(.asked("/Volumes/USB")); try await settle(m) { $0.problem != nil }
        let start = ContinuousClock.now
        m.quit(try #require(m.state.problem?.blockers.first)); try await settle(m) { $0.isDone }
        #expect(ContinuousClock.now - start < .milliseconds(300)); #expect(d.asked == ["USB"])
    }
    @Test func pulledOutIsNeverCalledSafe() async throws {
        let d = FakeDisks([usb], [.vanished]); let (m, _) = make(d, rows: [row])
        m.noticed(.released("/Volumes/USB")) // an older eject. It was plugged in again since
        m.refresh()
        m.eject(usb); d.state.withLock { $0.volumes = [] }
        try await settle(m) { !$0.isBusy }; #expect(!m.state.isDone)
    }
}
