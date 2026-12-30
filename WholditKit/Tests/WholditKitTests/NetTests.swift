import Foundation
import os
import Testing
@testable import WholditKit

/// Answers like nettop, takes a moment for it, and counts how many run at the same time.
final class FakeNettop: CommandRunning {
    private let state: OSAllocatedUnfairLock<(replies: [CommandOutput], runs: Int, now: Int, most: Int, cancelled: Int, arguments: [String])>
    let takes: Span
    init(_ replies: [CommandOutput], takes: Span = .milliseconds(2)) { state = .init(initialState: (replies, 0, 0, 0, 0, [])); self.takes = takes }
    var runs: Int { state.withLock { $0.runs } }
    var running: Int { state.withLock { $0.now } }
    var most: Int { state.withLock { $0.most } }
    var cancelled: Int { state.withLock { $0.cancelled } }
    var arguments: [String] { state.withLock { $0.arguments } }
    func then(_ new: [CommandOutput]) { state.withLock { $0.replies = new } }
    func run(_ executable: URL, _ arguments: [String], timeout: Span) async throws -> CommandOutput {
        let reply = state.withLock { s in
            s.runs += 1; s.now += 1; s.most = max(s.most, s.now); s.arguments = [executable.path] + arguments
            return s.replies.count > 1 ? s.replies.removeFirst() : s.replies[0]
        }
        defer { state.withLock { $0.now -= 1 } }
        do { try await Task.sleep(for: takes) } catch { state.withLock { $0.cancelled += 1 }; throw error }
        return reply
    }
}

@Suite(.timeLimit(.minutes(1))) @MainActor struct NetTests {
    let chrome = "/Applications/Google Chrome.app", steam = "/Applications/Steam.app"
    static func out(_ text: String, _ outcome: CommandOutput.Outcome = .exited(0)) -> CommandOutput { CommandOutput(outcome: outcome, stdout: Data(text.utf8), stderr: Data()) }
    /// The first sample is always huge, as on a Mac that has run for days.
    static func sample(_ rows: [(String, Int, Int)]) -> CommandOutput {
        out(",bytes_in,bytes_out,\n" + rows.map { "\($0.0),999999999999,999999999999,\n" }.joined() + ",bytes_in,bytes_out,\n" + rows.map { "\($0.0),\($0.1),\($0.2),\n" }.joined())
    }

    // MARK: Reading

    @Test func onlyTheSecondSampleCounts() throws {
        let rows = try #require(Nettop.parse(try fixture("nettop-download.csv")))
        #expect(rows.first { $0.name == "curl" } == Nettop.Row(name: "curl", pid: 44189, down: 11_433_260, up: 35))
        #expect(rows.first { $0.name == "Brave Browser H" }?.down == 5012)
        #expect(rows.first { $0.name == "mDNSResponder" }?.down ?? 0 < 1000, "it had moved much more before")
    }
    @Test func strangeNamesNeverHideTheNumber() throws {
        let rows = try #require(Nettop.parse(try fixture("nettop-names.csv")))
        #expect(rows.map(\.pid) == [37529, 37533, 37535, 37537, 37539, 37541, 37543, 37545, 37547, 37549])
        #expect(rows.first { $0.pid == 37535 }?.name == "a.b c.77"); #expect(rows.first { $0.pid == 37537 } == Nettop.Row(name: "x,5,6", pid: 37537, down: 1_568_936, up: 0))
        #expect(rows.first { $0.pid == 37539 }?.down == 1_569_016, "its name has a line break and commas in it")
    }
    @Test func anythingElseIsNoAnswer() {
        for text in ["", "nonsense", ",bytes_in,bytes_out,\ncurl.5,1,2,\n", ",bytes_out,bytes_in,\ncurl.5,1,2,\n,bytes_out,bytes_in,\ncurl.5,1,2,\n", ",bytes_in,bytes_out,\n,bytes_in,bytes_out,\n,bytes_in,bytes_out,\n"] { #expect(Nettop.parse(Data(text.utf8)) == nil, "\(text)") }
        #expect(Nettop.parse(Data(",bytes_in,bytes_out,\ncurl.5,1,2,\n,bytes_in,bytes_out,\n".utf8)) == [], "two samples, and nothing in the second")
        #expect(Nettop.parse(Data(",bytes_in,bytes_out,\n,bytes_in,bytes_out,\ncurl.5,-1,2,\ncurl,1,2,\ncurl.x,1,2,\ncurl.6,1,2,\n".utf8))?.map(\.pid) == [6])
    }

    // MARK: Who

    let daemons = ["/usr/libexec/nsurlsessiond", "/System/Library/PrivateFrameworks/CloudKitDaemon.framework/Support/cloudd", "/System/Library/PrivateFrameworks/iCloudDriveCore.framework/Versions/A/Support/bird", "/System/Library/CoreServices/Software Update.app/Contents/Resources/softwareupdated", "/System/Library/CoreServices/TimeMachine/backupd", "/usr/sbin/mDNSResponder", "/Users/me/cloudd"]
    func inspector(_ net: any CommandRunning, vpn: Bool = false, took: TimeInterval = 5) -> NetInspector {
        let p = [snap("\(chrome)/Contents/MacOS/Google Chrome", pid: 50), snap("\(chrome)/Contents/Frameworks/x/Google Chrome Helper.app/Contents/MacOS/Google Chrome Helper", pid: 51, parent: 50), snap("\(chrome)/Contents/Frameworks/x/Google Chrome Helper.app/Contents/MacOS/Google Chrome Helper", pid: 52, parent: 50),
                 snap("\(steam)/Contents/MacOS/Steam", pid: 60), snap("/usr/bin/curl", pid: 61), snap("/opt/x/tool", pid: 62)] + daemons.enumerated().map { snap($0.element, pid: pid_t(70 + $0.offset), uid: 0) }
        let apps = FakeApps([50: AppInfo(name: "Google Chrome", bundlePath: chrome, isRegular: true), 60: AppInfo(name: "Steam", bundlePath: steam, isRegular: true)])
        let clock = OSAllocatedUnfairLock<TimeInterval>(initialState: 0)
        return NetInspector(runner: net, resolver: ProcessResolver(processes: FakeProcesses(p), apps: apps, guard: ProcessGuard(userID: 501, ownPID: 999)), hasVPN: { vpn }, clock: { clock.withLock { $0 += took; return $0 } })
    }
    func look(_ rows: [(String, Int, Int)], vpn: Bool = false) async -> NetReport { await inspector(FakeNettop([Self.sample(rows)]), vpn: vpn).look() }

    @Test func helpersCountForTheirApp() async throws {
        let r = await look([("Google Chrome H.51", 10_000_000, 500_000), ("Steam.60", 1_000_000, 0), ("Google Chrome H.52", 11_000_000, 0)])
        #expect(r.uses.map { Labels.netName($0) } == ["Google Chrome", "Steam"]); let first = try #require(r.leader)
        #expect(first.down == 4_200_000); #expect(first.up == 100_000); #expect(first.blocker?.quitTarget?.pid == 50); #expect(r.isReliable)
    }
    @Test func itLeavesOutThisMacAndAsksForFiveSeconds() async {
        let net = FakeNettop([Self.sample([])]); _ = await inspector(net).look()
        #expect(net.arguments == ["/usr/bin/nettop", "-P", "-x", "-n", "-d", "-s", "5", "-L", "2", "-t", "external", "-J", "bytes_in,bytes_out"])
    }
    /// Seen with Cloudflare WARP: with only `external`, everything belongs to the VPN's app, and the app behind it isn't there.
    @Test func withAVPNTheAppsBehindItAreMeasuredToo() async throws {
        let net = FakeNettop([Self.out(String(decoding: try fixture("nettop-vpn.csv"), as: UTF8.self).replacingOccurrences(of: "curl.52450", with: "curl.61").replacingOccurrences(of: "CloudflareWARP.596", with: "tool.62"))])
        let r = await inspector(net, vpn: true).look()
        #expect(net.arguments == ["/usr/bin/nettop", "-P", "-x", "-n", "-d", "-s", "5", "-L", "2", "-t", "external", "-t", "undefined", "-J", "bytes_in,bytes_out"])
        #expect(r.uses.map { $0.blocker?.processes.first?.pid } == [62, 61]); #expect(r.leader == nil, "the VPN's app and curl moved the same bytes"); #expect(Labels.netNote(r)?.contains("VPN") == true)
    }
    /// Seen on this Mac: what a network drive moves belongs to the core of macOS, which has no program of its own.
    @Test func theCoreOfMacOSHasNotClosed() async throws {
        let rows = try #require(Nettop.parse(try fixture("nettop-network-drive.csv"))); #expect(rows.first { $0.pid == 0 } == Nettop.Row(name: "kernel_task", pid: 0, down: 1016, up: 870))
        let r = await look([("kernel_task.0", 9_000_000, 100), ("gone.4000", 1_000_000, 0)]), use = try #require(r.leader)
        #expect(Labels.netHeadline(.shown(r, nil, note: nil)) == "macOS itself is using the most internet"); #expect(use.blocker?.kind == .system); #expect(use.blocker?.quitTarget == nil)
        #expect(Labels.netLine(.shown(r, nil, note: nil))?.contains("network drive") == true); #expect(r.uses.map { Labels.netName($0) } == ["macOS itself", "Something that has closed"])
    }
    @Test func tinyThingsAreLeftOut() async {
        let r = await look([("Steam.60", 60_000, 60_000), ("tool.62", 0, 0), ("Google Chrome.50", 400, 90)])
        #expect(r.uses.isEmpty); #expect(r.leader == nil); #expect(r.isReliable)
        #expect(Labels.netHeadline(.shown(r, nil, note: nil)) == "Your internet is quiet")
    }
    @Test func atMostFiveAreShown() async {
        let r = await look((0..<5).map { ("d.\(70 + $0)", 1_000_000 * ($0 + 1), 0) } + [("Steam.60", 900_000, 0), ("Google Chrome.50", 9_900_000, 0), ("curl.61", 800_000, 0), ("tool.62", 700_000, 0)])
        #expect(r.uses.count == 5); #expect(r.leader?.blocker?.displayName == "Google Chrome")
    }
    @Test func withoutAClearLeaderBothAreNamed() async {
        let r = await look([("Steam.60", 10_000_000, 0), ("Google Chrome.50", 9_000_000, 0)])
        #expect(r.leader == nil); #expect(Labels.netHeadline(.shown(r, nil, note: nil)) == "Steam and Google Chrome are using the most internet")
    }
    @Test func macOSItselfIsPutInPlainWordsAndNeverQuit() async throws {
        for (pid, words) in [(70, "macOS is downloading something"), (71, "iCloud is syncing"), (72, "iCloud is syncing"), (73, "macOS is downloading an update"), (75, "mDNSResponder is using the most internet")] {
            let r = await look([("d.\(pid)", 9_000_000, 100)]), use = try #require(r.leader)
            #expect(Labels.netHeadline(.shown(r, nil, note: nil)) == words); #expect(use.blocker?.quitTarget == nil)
        }
        let session = await look([("nsurlsessiond.70", 9_000_000, 100)])
        #expect(Labels.netLine(.shown(session, nil, note: nil))?.contains("doesn't say which") == true); #expect(Labels.netLine(.shown(session, nil, note: nil))?.contains("iCloud") == true, "iCloud Drive uses it as well")
        let sending = await look([("backupd.74", 100, 9_000_000)]), restoring = await look([("backupd.74", 9_000_000, 100)])
        #expect(Labels.netHeadline(.shown(sending, nil, note: nil)) == "Time Machine is backing up"); #expect(Labels.netHeadline(.shown(restoring, nil, note: nil)) == "Time Machine is using the most internet")
        let both = await look([("cloudd.71", 5_000_000, 0), ("bird.72", 5_000_000, 0)]); #expect(both.uses.count == 1, "both are iCloud")
        let fake = await look([("cloudd.76", 5_000_000, 0)]); #expect(fake.leader?.service == nil, "anyone can name a program cloudd"); #expect(!Labels.netHeadline(.shown(fake, nil, note: nil)).contains("iCloud"))
    }
    @Test func whatHasClosedInTheMeantimeHasNoName() async throws {
        let r = await look([("gone.4000", 9_000_000, 0)]); let use = try #require(r.leader)
        #expect(use.blocker == nil); #expect(Labels.netLine(.shown(r, nil, note: nil))?.contains("right now") == false); #expect(!Labels.netHeadline(.shown(r, nil, note: nil)).contains("gone"))
    }
    /// Seen on this Mac: it slept for 15 minutes in the middle, and the "five seconds" had everything of that time.
    @Test func aMacThatSleptInBetweenIsNoAnswer() async { #expect(await !inspector(FakeNettop([Self.sample([("Steam.60", 9_000_000, 0)])]), took: 900).look().isReliable) }
    @Test func noAnswerIsNotQuiet() async {
        for reply in [Self.out(""), Self.out("", .timedOut), Self.out(",bytes_in,bytes_out,\n,bytes_in,bytes_out,\n", .exited(1))] {
            let r = await inspector(FakeNettop([reply])).look(); #expect(!r.isReliable); #expect(!Labels.netHeadline(.shown(r, nil, note: nil)).contains("quiet"))
        }
    }
    @Test func speedsAreShort() {
        #expect([4_200_000, 12_600_000, 999_600, 340_400, 1_250_000_000].map { Labels.netSize($0) } == ["4.2 MB", "13 MB", "1 MB", "340 KB", "1.3 GB"])
    }
    @Test func theCardSaysOnlyWhatIsTrueNow() async {
        let r = await look([("Google Chrome H.51", 21_000_000, 0)], vpn: true), line = Labels.netLine(.shown(r, nil, note: nil)) ?? ""
        #expect(line.hasPrefix("4.2 MB down each second, right now.")); #expect(line.contains("home network")); #expect(Labels.netNote(r)?.contains("VPN") == true)
        #expect(Labels.netLine(.shown(r.aged, nil, note: nil))?.contains("right now") == false); #expect(Labels.netHeadline(.shown(r.aged, nil, note: nil)) == "Google Chrome was using the most internet")
        #expect(Labels.announcement(.shown(r.aged, nil, note: nil)) == Labels.announcement(.shown(r, nil, note: nil)), "VoiceOver doesn't say it twice")
    }

    /// macOS has tunnels of its own on every Mac, without such an address.
    @Test func onlyATunnelWithANormalAddressIsAVPN() {
        #expect(VPN.isTunnel("utun6", family: sa_family_t(AF_INET), isUp: true)); #expect(VPN.isTunnel("ppp0", family: sa_family_t(AF_INET), isUp: true))
        #expect(!VPN.isTunnel("utun0", family: sa_family_t(AF_INET6), isUp: true)); #expect(!VPN.isTunnel("utun6", family: sa_family_t(AF_INET), isUp: false)); #expect(!VPN.isTunnel("en0", family: sa_family_t(AF_INET), isUp: true))
    }

    // MARK: The card

    func model(_ net: FakeNettop, _ q: FakeQuitter = FakeQuitter(), old: Span = .seconds(30)) -> NetModel { let m = NetModel(inspector: inspector(net), quitter: q, recheck: .milliseconds(1), staysTrue: old); m.isShown = true; return m }
    func settle(_ m: NetModel, until done: (NetState) -> Bool) async throws {
        for _ in 0..<800 { if done(m.state) { return }; try await Task.sleep(for: .milliseconds(3)) }
        Issue.record("stuck in \(m.state)")
    }
    let busy = NetTests.sample([("Google Chrome H.51", 21_000_000, 0), ("Steam.60", 1_000_000, 0)]), quiet = NetTests.sample([("Steam.60", 100, 0)])

    @Test func nothingIsMeasuredUnlessAsked() async throws {
        let net = FakeNettop([busy]), m = model(net); try await Task.sleep(for: .milliseconds(30)); #expect(net.runs == 0)
        m.check(); #expect(Labels.netHeadline(m.state) == "Watching for 5 seconds…"); try await settle(m) { !$0.isMeasuring }; #expect(net.runs == 1); #expect(m.state.mood == .found)
        try await Task.sleep(for: .milliseconds(30)); #expect(net.runs == 1)
    }
    @Test func closingTheCardOrTheWindowStopsIt() async throws {
        for closes in [{ (m: NetModel) in m.reset() }, { $0.isShown = false }] {
            let net = FakeNettop([busy], takes: .seconds(20)), m = model(net); m.check()
            for _ in 0..<400 where net.running == 0 { try await Task.sleep(for: .milliseconds(2)) }
            closes(m); for _ in 0..<400 where net.running > 0 { try await Task.sleep(for: .milliseconds(2)) }
            #expect(net.cancelled == 1); #expect(net.running == 0); #expect(m.state.isIdle)
        }
    }
    @Test func onlyOneRunsAtATime() async throws {
        let net = FakeNettop([busy], takes: .milliseconds(20)), m = model(net)
        for _ in 0..<6 { m.check(); try await Task.sleep(for: .milliseconds(4)) }
        try await settle(m) { !$0.isMeasuring }; #expect(net.most == 1)
    }
    @Test func itGetsOld() async throws {
        let m = model(FakeNettop([busy]), old: .milliseconds(20)); m.check(); try await settle(m) { $0.report?.isOld == true }
    }
    @Test func anotherOneCanBeOpenedAndQuit() async throws {
        let net = FakeNettop([busy]), q = FakeQuitter(), m = model(net, q); m.check(); try await settle(m) { !$0.isMeasuring }
        #expect(m.quitTarget?.pid == 50); m.open(try #require(m.state.report?.uses.last)); #expect(m.quitTarget?.pid == 60); m.back(); #expect(m.quitTarget?.pid == 50); m.show()
        net.then([quiet]); m.quit(); try await settle(m) { $0.isReleased }
        for _ in 0..<50 where q.log.count < 2 { try await Task.sleep(for: .milliseconds(3)) }
        #expect(q.log.sorted() == ["ask 50", "show 50"]); #expect(net.runs == 2); #expect(m.state.mood == .popped); #expect(Labels.netHeadline(m.state) == "Google Chrome has closed")
    }
    @Test func comingBackIsNoSuccess() async throws {
        let m = model(FakeNettop([busy])); m.check(); try await settle(m) { !$0.isMeasuring }
        m.quit(); try await settle(m) { $0.note != nil }; #expect(!m.state.isReleased); #expect(m.state.mood != .popped)
    }
    @Test func forceComesLastAndOnlyWhenConfirmed() async throws {
        let q = FakeQuitter(exitsAfterWaits: 1000), m = model(FakeNettop([busy]), q); m.check(); try await settle(m) { !$0.isMeasuring }
        m.forceQuit(userConfirmed: true); #expect(q.log.isEmpty)
        m.quit(); try await settle(m) { $0.waitStage == .canForce }; m.forceQuit(userConfirmed: false); #expect(q.log == ["ask 50"])
        m.stopWaiting(); #expect(m.state.waitStage == nil); #expect(m.state.report != nil)
    }
    @Test func aRealMacAnswers() async { let r = await NetInspector().look(); #expect(r.uses.count <= 5) }
}
