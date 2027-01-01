import DiskArbitration
import Foundation
import os
import Testing
@testable import WholditKit

func drive(_ name: String, disk: String? = "disk9", isInternal: Bool? = false, isRoot: Bool = false, isVisible: Bool = true) -> Volume {
    Volume(url: URL(fileURLWithPath: isRoot ? "/" : "/Volumes/\(name)"), name: name, disk: disk, isInternal: isInternal, isRoot: isRoot, isVisible: isVisible)
}

final class FakeDisks: VolumeHandling {
    struct State { var volumes: [Volume]; var replies: [EjectResult]; var asked: [String] = [] }
    let state: OSAllocatedUnfairLock<State>
    let delay: Span
    init(_ volumes: [Volume], _ replies: [EjectResult], delay: Span = .zero) { state = .init(initialState: State(volumes: volumes, replies: replies)); self.delay = delay }
    var asked: [String] { state.withLock { $0.asked } }
    func mounted() -> [Volume] { state.withLock { $0.volumes } }
    func eject(_ volume: Volume) async -> EjectResult {
        let reply = state.withLock { s in s.asked.append(volume.name); return s.replies.count > 1 ? s.replies.removeFirst() : s.replies[0] }
        try? await Task.sleep(for: delay)
        return reply
    }
}

final class FakeQuitter: ProcessQuitting {
    let exitsAfter: Int
    let error: ProcessActionError?
    private let calls = OSAllocatedUnfairLock<[String]>(initialState: [])
    private let waits = OSAllocatedUnfairLock(initialState: 0)
    let stubborn: [EndedApp]
    init(exitsAfterWaits: Int = 1, error: ProcessActionError? = nil, stubborn: [EndedApp] = []) { exitsAfter = exitsAfterWaits; self.error = error; self.stubborn = stubborn }
    func removeDot(_ app: EndedApp) async -> Bool { calls.withLock { $0.append("dot \(app.pid)") }; return !stubborn.contains(app) }
    var log: [String] { calls.withLock { $0 } }
    func askToQuit(_ id: ProcessIdentity) async throws { calls.withLock { $0.append("ask \(id.pid)") }; if let error { throw error } }
    func forceQuit(_ id: ProcessIdentity, userConfirmed: Bool) async throws { calls.withLock { $0.append("force \(id.pid) \(userConfirmed)") }; waits.withLock { $0 = 1000 } }
    func waitForExit(_ id: ProcessIdentity, timeout: Span) async -> Bool {
        try? await Task.sleep(for: .milliseconds(5))
        return waits.withLock { $0 += 1; return $0 >= exitsAfter }
    }
    func show(_ id: ProcessIdentity) async -> Bool { calls.withLock { $0.append("show \(id.pid)") }; return true }
}

@Suite(.timeLimit(.minutes(1))) @MainActor struct DriveTests {
    let vlc = "/Applications/VLC.app"
    func model(_ disks: FakeDisks, quitter: FakeQuitter = FakeQuitter(), rows: [OpenFileProcess] = [], status: ScanStatus = .finished, processes: [ProcessSnapshot]? = nil) -> DriveModel {
        let resolver = ProcessResolver(processes: FakeProcesses(processes ?? [snap("\(vlc)/Contents/MacOS/VLC", pid: 50)]),
                                       apps: FakeApps([50: AppInfo(name: "VLC", bundlePath: vlc, isRegular: true)]), guard: ProcessGuard(userID: 501, ownPID: 999))
        return DriveModel(disks: disks, scanner: FakeScanner(result: ScanResult(processes: rows, status: status)), resolver: resolver, quitter: quitter, retryPause: .milliseconds(1))
    }
    func settle(_ m: DriveModel, until done: (DriveState) -> Bool) async throws {
        for _ in 0..<600 { if done(m.state) { return }; try await Task.sleep(for: .milliseconds(5)) }
        Issue.record("stuck in \(m.state)")
    }
    let row = OpenFileProcess(pid: 50, command: "VLC", user: "user", files: [OpenFile(descriptor: .open("3"), access: "r", name: "/Volumes/USB/lecture.mp4")])

    /// "Check with Wholdit" in Finder must not eject anything by surprise.
    @Test func checkingADriveFromFinderAsksBeforeEjecting() async throws {
        let d = FakeDisks([drive("USB")], [.ejected]); let m = model(d)
        m.drop([drive("USB").url], asksFirst: true)
        guard case .confirming(let v, let others) = m.state else { Issue.record("\(m.state)"); return }
        #expect(d.asked.isEmpty); #expect(others.isEmpty); #expect(Labels.confirmEject(others) == "Eject")
        m.eject(v); try await settle(m) { $0.isDone }; #expect(d.asked == ["USB"])
    }
    @Test func finderShowsTheSameWords() throws {
        let project = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../project.yml").standardizedFileURL
        #expect(try String(contentsOf: project, encoding: .utf8).contains("default: \(Labels.service)"))
    }
    /// A drive that is failing can keep macOS busy for half a minute.
    @Test func aSlowEjectCanBeLeftAloneAndIsForgotten() async throws {
        let d = FakeDisks([drive("USB")], [.failed("slow"), .ejected], delay: .milliseconds(600)); let m = model(d)
        m.eject(drive("USB")); try await Task.sleep(for: .milliseconds(20)); #expect(m.state.isBusy)
        m.reset(); try await Task.sleep(for: .milliseconds(800)); #expect(m.state.isIdle, "the old answer comes too late")
        m.eject(drive("USB")); try await settle(m) { $0.isDone }
    }
    @Test func freeDriveEjectsInOneStep() async throws {
        let d = FakeDisks([drive("USB")], [.ejected]); let m = model(d)
        m.eject(drive("USB")); try await settle(m) { $0.isDone }
        #expect(d.asked == ["USB"])
        guard case .done(let names) = m.state else { return }
        #expect(names == ["USB"])
    }
    @Test func blockedDriveNamesTheAppAndMergesTheRefusingProcess() async throws {
        let m = model(FakeDisks([drive("USB")], [.blocked(by: 60, volume: nil)]), rows: [row],
                      processes: [snap("\(vlc)/Contents/MacOS/VLC", pid: 50), snap("/opt/bin/node", pid: 60)])
        m.eject(drive("USB")); try await settle(m) { $0.problem != nil }
        #expect(m.state.problem?.blockers.map(\.displayName) == ["VLC", "Node"])
        #expect(m.state.problem?.completeness == .complete)
    }
    @Test func nobodyFoundIsUnknownNotFree() async throws {
        for (status, want) in [(ScanStatus.finished, Completeness.blockedButUnknown), (.timedOut, .blockedButUnknown)] {
            let m = model(FakeDisks([drive("USB")], [.blocked(by: nil, volume: nil)]), status: status)
            m.eject(drive("USB")); try await settle(m) { $0.problem != nil }
            #expect(m.state.problem?.blockers.isEmpty == true); #expect(m.state.problem?.completeness == want)
        }
    }
    @Test func failuresNeverLookSafe() async throws {
        for reply in [EjectResult.blocked(by: nil, volume: nil), .failed("x"), .refused, .noAnswer, .vanished, .stillHeld(by: nil), .stillHeld(by: 50)] {
            let m = model(FakeDisks([drive("USB")], [reply]))
            m.eject(drive("USB")); try await settle(m) { !$0.isBusy }
            #expect(!m.state.isDone, "\(reply)")
        }
    }
    /// The files are closed and the drive is off the desktop, but a program said no when macOS wanted to let go of the disk.
    @Test func aDiskThatIsStillHeldNamesWhoSaidNo() async throws {
        for (pid, name) in [(pid_t(50), "VLC"), (nil, nil), (77, nil)] as [(pid_t?, String?)] {
            let m = model(FakeDisks([drive("USB")], [.stillHeld(by: pid)]))
            m.eject(drive("USB")); try await settle(m) { !$0.isBusy }
            guard case .failed(let words) = m.state else { Issue.record("\(m.state)"); return }
            #expect(words == Sentences.stillHeld("USB", by: name)); #expect(words.contains("Don't unplug it yet"))
        }
    }
    /// macOS reports the volume as released a moment before it lets go of the disk, and that last step can still fail.
    @Test func releasedDuringOurOwnEjectIsNotSafeYet() async throws {
        let d = FakeDisks([drive("USB")], [.blocked(by: 50, volume: nil), .stillHeld(by: 50)], delay: .milliseconds(60)); let m = model(d, rows: [row])
        m.eject(drive("USB")); try await settle(m) { $0.problem != nil }
        m.quit(try #require(m.state.problem?.blockers.first))
        for _ in 0..<400 where d.asked.count < 2 { try await Task.sleep(for: .milliseconds(1)) }
        d.state.withLock { $0.volumes = [] }; m.noticed(.released("/Volumes/USB")); #expect(!m.state.isDone, "macOS hasn't let go of the disk")
        try await settle(m) { if case .failed = $0 { true } else { false } }
    }
    @Test func anEjectThatWorksAfterStopWaitingIsStillNoticed() async throws {
        let d = FakeDisks([drive("USB")], [.blocked(by: 50, volume: nil), .ejected], delay: .milliseconds(60)); let m = model(d, rows: [row])
        m.eject(drive("USB")); try await settle(m) { $0.problem != nil }
        m.quit(try #require(m.state.problem?.blockers.first))
        for _ in 0..<400 where d.asked.count < 2 { try await Task.sleep(for: .milliseconds(1)) }
        m.stopWaiting(); d.state.withLock { $0.volumes = [] }; m.noticed(.released("/Volumes/USB"))
        try await settle(m) { $0.isDone }
    }
    @Test func quitThenEject() async throws {
        let d = FakeDisks([drive("USB")], [.blocked(by: 50, volume: nil), .blocked(by: 50, volume: nil), .ejected]); let q = FakeQuitter(); let m = model(d, quitter: q, rows: [row])
        m.eject(drive("USB")); try await settle(m) { $0.problem != nil }
        m.quit(try #require(m.state.problem?.blockers.first)); try await settle(m) { $0.isDone }
        #expect(q.log == ["ask 50"]); #expect(d.asked.count == 3)
    }
    @Test func waitsForAnAppThatIsAskingToSaveAndOffersForceOnlyLast() async throws {
        let d = FakeDisks([drive("USB")], [.blocked(by: 50, volume: nil)]); let q = FakeQuitter(exitsAfterWaits: 1000); let m = model(d, quitter: q, rows: [row])
        m.eject(drive("USB")); try await settle(m) { $0.problem != nil }
        let b = try #require(m.state.problem?.blockers.first)
        m.forceQuit(b, userConfirmed: true) // not allowed from here
        #expect(q.log.isEmpty)
        m.quit(b); try await settle(m) { $0.waitStage == .canForce }
        #expect(d.asked.count == 1, "must not eject while the app is still open")
        m.forceQuit(b, userConfirmed: false); #expect(!q.log.contains { $0.hasPrefix("force") })
        m.forceQuit(b, userConfirmed: true); try await settle(m) { $0.problem != nil && $0.waitStage == nil }
        #expect(q.log == ["ask 50", "force 50 true"])
    }
    @Test func stopWaitingGoesBackToTheList() async throws {
        let m = model(FakeDisks([drive("USB")], [.blocked(by: 50, volume: nil)]), quitter: FakeQuitter(exitsAfterWaits: 1000), rows: [row])
        m.eject(drive("USB")); try await settle(m) { $0.problem != nil }
        m.quit(try #require(m.state.problem?.blockers.first)); try await settle(m) { $0.waitStage != nil }
        m.stopWaiting(); #expect(m.state.waitStage == nil); #expect(m.state.problem != nil)
        try await Task.sleep(for: .milliseconds(50)); #expect(m.state.waitStage == nil)
    }
    @Test func lateResultOfAnOldDropIsIgnored() async throws {
        let d = FakeDisks([drive("A", disk: "disk1"), drive("B", disk: "disk2")], [.ejected, .failed("B failed")], delay: .milliseconds(60)); let m = model(d)
        m.eject(drive("A", disk: "disk1")); try await Task.sleep(for: .milliseconds(20))
        m.eject(drive("B", disk: "disk2")); try await settle(m) { !$0.isBusy }
        try await Task.sleep(for: .milliseconds(100)); #expect(!m.state.isDone)
    }
    @Test func siblingsAreNamedBeforeAnythingEjects() async throws {
        let a = drive("Photos"), b = drive("Backup"), hidden = drive("Hidden", isVisible: false), other = drive("Else", disk: "disk7")
        let d = FakeDisks([a, b, hidden, other], [.ejected]); let m = model(d)
        m.drop([a.url]); #expect(d.asked.isEmpty)
        guard case .confirming(let v, let others) = m.state else { Issue.record("\(m.state)"); return }
        #expect(v == a); #expect(others == ["Backup"])
        m.eject(v); try await settle(m) { $0.isDone }
        guard case .done(let names) = m.state else { return }
        #expect(names == ["Photos", "Backup"])
    }
    @Test func startupAndInternalDisksAreNeverOffered() async throws {
        let root = drive("Macintosh HD", disk: "disk0", isInternal: true, isRoot: true), data = drive("Data2", disk: "disk0", isInternal: nil), inside = drive("Inside", disk: "disk3", isInternal: true)
        let image = drive("Installer", disk: "disk5", isInternal: nil), share = drive("Share", disk: nil, isInternal: nil)
        let all = [root, data, inside, image, share]
        #expect(all.filter { VolumeRules.mayEject($0, among: all) }.map(\.name) == ["Installer", "Share"])
        let d = FakeDisks(all, [.ejected]); let m = model(d); m.refresh()
        #expect(m.drives.map(\.name) == ["Installer", "Share"])
        for v in [root, data, inside] { m.drop([v.url]); try await settle(m) { !$0.isBusy }; #expect(!m.state.isDone) }
        #expect(d.asked.isEmpty)
        #expect(await VolumeActions().eject(drive("Macintosh HD", isRoot: true)) == .refused) // the real one says no too
    }
    @Test func filesAreLeftToTheFileScreen() async throws {
        let d = FakeDisks([drive("USB")], [.ejected]); let m = model(d)
        #expect(!m.drop([URL(fileURLWithPath: "/Volumes/USB/a.txt")])); #expect(d.asked.isEmpty)
        guard case .idle = m.state else { Issue.record("\(m.state)"); return }
    }
    @Test func identityChangeStartsOver() async throws {
        let d = FakeDisks([drive("USB")], [.blocked(by: 50, volume: nil)]); let q = FakeQuitter(error: .changed); let m = model(d, quitter: q, rows: [row])
        m.eject(drive("USB")); try await settle(m) { $0.problem != nil }
        m.quit(try #require(m.state.problem?.blockers.first)); try await settle(m) { $0.problem?.note != nil }
        #expect(m.state.problem?.note == Sentences.changedWhileLooking); #expect(d.asked.count == 1)
    }
}

/// Uses a disk image it makes itself. Skip with WHOLDIT_SKIP_DISK=1 where images can't be attached.
/// 4 seconds on a real Mac, but up to 63 on GitHub's Intel Macs. The limit is only for a test that hangs.
@Suite(.enabled(if: ProcessInfo.processInfo.environment["WHOLDIT_SKIP_DISK"] == nil), .timeLimit(.minutes(3))) struct RealDiskTests {
    func sh(_ tool: String, _ args: [String]) async throws -> String {
        let r = try await CommandRunner().run(URL(fileURLWithPath: tool), args, timeout: .seconds(60))
        try #require(r.outcome == .exited(0), "\(tool) \(args): \(String(decoding: r.stderr, as: UTF8.self))")
        return String(decoding: r.stdout, as: UTF8.self)
    }
    @Test func heldSiblingBlocksIsNamedAndThenBothEject() async throws {
        let tag = String(UUID().uuidString.prefix(6)), a = "WH-\(tag)-A", b = "WH-\(tag)-B"
        let image = FileManager.default.temporaryDirectory.appendingPathComponent("wholdit-\(tag).dmg")
        defer { try? FileManager.default.removeItem(at: image) }
        _ = try await sh("/usr/bin/hdiutil", ["create", "-size", "40m", "-layout", "NONE", "-type", "UDIF", image.path])
        let attached = try await sh("/usr/bin/hdiutil", ["attach", "-nomount", image.path])
        let device = try #require(attached.split(whereSeparator: \.isWhitespace).first.map(String.init))
        try #require(device.hasPrefix("/dev/disk"))
        do {
            try #require(try await sh("/usr/sbin/diskutil", ["info", device]).contains("Disk Image"))
            _ = try await sh("/usr/sbin/diskutil", ["partitionDisk", device, "2", "GPT", "JHFS+", a, "50%", "JHFS+", b, "R"])
            let disks = VolumeActions(), all = disks.mounted()
            let va = try #require(all.first { $0.name == a }), vb = try #require(all.first { $0.name == b })
            #expect(VolumeRules.sharing(va, among: all).map(\.name).sorted() == [a, b])
            #expect(VolumeRules.mayEject(va, among: all))

            let file = vb.url.appendingPathComponent("lecture नोट्स.txt"); try "x".write(to: file, atomically: true, encoding: .utf8)
            let holder = Process(); holder.executableURL = URL(fileURLWithPath: "/usr/bin/tail"); holder.arguments = ["-f", file.path]; holder.standardOutput = FileHandle.nullDevice
            try holder.run(); defer { if holder.isRunning { holder.terminate() } }
            var rows: [OpenFileProcess] = []
            for _ in 0..<50 where rows.isEmpty { try await Task.sleep(for: .milliseconds(100)); rows = await LsofScanner().volumes([va.url, vb.url]).processes.filter { $0.pid == holder.processIdentifier } }
            #expect(rows.first?.files.map(\.name) == [file.path])
            #expect(await disks.eject(va) == .blocked(by: holder.processIdentifier, volume: vb.url))
            #expect(disks.mounted().filter { [a, b].contains($0.name) }.count == 2)

            holder.terminate() // not waitUntilExit(): it can hang forever in async code
            var results = [await disks.eject(va)]
            for _ in 0..<20 where ![.ejected, .vanished].contains(results.last) { try await Task.sleep(for: .milliseconds(250)); results.append(await disks.eject(va)) }
            // A slow Mac can need longer than we wait, or somebody else has the disk for some seconds. Saying so is right, and then its volumes are gone at the next look.
            // Seen on GitHub's Intel Mac: [stillHeld(by: 237), vanished]. Never the program that has already closed.
            let slow: [EjectResult] = results.suffix(2)
            var isHonest = results.last == .ejected || slow == [.noAnswer, .vanished]
            if slow.count == 2, case .stillHeld(let other) = slow[0], slow[1] == .vanished { isHonest = other != holder.processIdentifier }
            #expect(isHonest, "\(results)")
            #expect(disks.mounted().filter { [a, b].contains($0.name) }.isEmpty)
            #expect(await disks.eject(va) == .vanished)
            #expect(await putAway(image, device), "the test left its own disk behind")
        } catch {
            _ = await putAway(image, device)
            throw error
        }
    }

    /// Says no when macOS wants to let go of one disk, `times` times. That happens after its volumes are off.
    final class LastStepRefuser: @unchecked Sendable {
        let session = DASessionCreate(nil)!, left: OSAllocatedUnfairLock<Int>
        static let asked: DADiskEjectApprovalCallback = { _, context in
            let me = Unmanaged<LastStepRefuser>.fromOpaque(context!).takeUnretainedValue()
            let refuse = me.left.withLock { n in defer { n -= 1 }; return n > 0 }
            return refuse ? Unmanaged.passRetained(DADissenterCreate(nil, DAReturn(kDAReturnBusy), nil)) : nil
        }
        init(_ disk: String, times: Int) {
            left = .init(initialState: times)
            DARegisterDiskEjectApprovalCallback(session, [kDADiskDescriptionMediaBSDNameKey: disk] as CFDictionary, Self.asked, Unmanaged.passUnretained(self).toOpaque())
            DASessionSetDispatchQueue(session, DispatchQueue(label: "refuser"))
        }
        /// From here on it says yes, and macOS stops asking it.
        func stop() {
            left.withLock { $0 = 0 }
            DAUnregisterCallback(session, unsafeBitCast(Self.asked, to: UnsafeMutableRawPointer.self), Unmanaged.passUnretained(self).toOpaque())
            DASessionSetDispatchQueue(session, nil)
        }
    }
    /// An APFS drive is a container on top of the real disk. A "no" to either of them counts.
    @Test(arguments: [true, false], [2, 1000]) func aRefusalAtTheLastStepIsTriedAgainAndNeverLooksFree(container: Bool, times: Int) async throws {
        let name = "WH-\(UUID().uuidString.prefix(6))-L"
        let image = FileManager.default.temporaryDirectory.appendingPathComponent("\(name).dmg")
        defer { try? FileManager.default.removeItem(at: image) }
        _ = try await sh("/usr/bin/hdiutil", ["create", "-size", "20m", "-fs", "APFS", "-volname", name, "-type", "UDIF", image.path])
        let attached = try await sh("/usr/bin/hdiutil", ["attach", "-noautoopen", image.path])
        let device = try #require(attached.split(whereSeparator: \.isWhitespace).first.map(String.init))
        try #require(device.hasPrefix("/dev/disk"))
        do {
            let disks = VolumeActions(), volume = try #require(disks.mounted().first { $0.name == name })
            let layers = WholeDisk.layers(under: [try #require(volume.device)]).map(\.name)
            #expect(layers.count == 2); #expect(layers.last == volume.disk)
            let refuser = LastStepRefuser(try #require(container ? layers.first : layers.last), times: times)
            defer { refuser.stop() }
            let result = await disks.eject(volume)
            #expect(result == (times == 2 ? .ejected : .stillHeld(by: getpid())), "\(result)")
            #expect(!disks.mounted().contains { $0.name == name })
        } catch { Issue.record(error) }
        #expect(await putAway(image, device), "the test left its own disk behind")
    }
    /// Detaches a test's own disk image, never by force. A slow Mac can say "Resource busy" for a while after the last user is gone.
    /// If that takes long, the log says why, so that nobody has to guess.
    func putAway(_ image: URL, _ device: String) async -> Bool {
        let start = Moment.now
        var tries = 0, said = "", refusal = ""
        func run(_ tool: String, _ args: [String]) async -> (ok: Bool, text: String) {
            guard let r = try? await CommandRunner().run(URL(fileURLWithPath: tool), args, timeout: .seconds(30)) else { return (false, "no answer") }
            return (r.outcome == .exited(0), String(decoding: r.stdout + r.stderr, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines))
        }
        func report(_ end: String) { if tries > 10 { print("putAway \(device): \(end) after \(tries) tries in \(Moment.now - start). hdiutil: \(said). diskutil: \(refusal)") } }
        while Moment.now < start + .seconds(60) {
            let info = await run("/usr/bin/hdiutil", ["info"])
            if info.ok, !info.text.contains(image.lastPathComponent) { report("gone"); return true }
            // Only while our image is attached, because the name of the device is used again.
            if info.ok {
                tries += 1
                said = await run("/usr/bin/hdiutil", ["detach", device]).text
                if tries == 10 { refusal = await run("/usr/sbin/diskutil", ["eject", device]).text } // names the program that says no
            }
            try? await Task.sleep(for: .milliseconds(500))
        }
        report("still there"); return false
    }

    /// The whole way: another program asks macOS to eject, macOS refuses, and we name who is holding it.
    @MainActor @Test func ejectStartedByAnotherProgramIsNoticed() async throws {
        let name = "WH-\(UUID().uuidString.prefix(6))-N"
        let image = FileManager.default.temporaryDirectory.appendingPathComponent("\(name).dmg")
        defer { try? FileManager.default.removeItem(at: image) }
        _ = try await sh("/usr/bin/hdiutil", ["create", "-size", "20m", "-fs", "APFS", "-volname", name, "-type", "UDIF", image.path])
        let attached = try await sh("/usr/bin/hdiutil", ["attach", "-noautoopen", image.path])
        let disk = try #require(attached.split(whereSeparator: \.isWhitespace).first.map(String.init))
        try #require(disk.hasPrefix("/dev/disk"))
        do {
            let model = DriveModel(), path = "/Volumes/\(name)"
            // Other tests eject their own disks at the same time.
            let watcher = EjectWatcher { news in if news.path == path { Task { @MainActor in model.noticed(news) } } }
            defer { withExtendedLifetime(watcher) {} }
            let file = "\(path)/lecture.txt"; try "x".write(toFile: file, atomically: true, encoding: .utf8)
            let holder = Process(); holder.executableURL = URL(fileURLWithPath: "/usr/bin/tail"); holder.arguments = ["-f", file]; holder.standardOutput = FileHandle.nullDevice
            try holder.run(); defer { if holder.isRunning { holder.terminate() } }
            try await Task.sleep(for: .milliseconds(500))

            #expect(try await CommandRunner().run(URL(fileURLWithPath: "/usr/sbin/diskutil"), ["eject", disk], timeout: .seconds(30)).outcome != .exited(0))
            for _ in 0..<100 where model.state.problem == nil { try await Task.sleep(for: .milliseconds(100)) }
            #expect(model.state.problem?.blockers.flatMap(\.processes).map(\.pid) == [holder.processIdentifier])

            holder.terminate(); try await Task.sleep(for: .milliseconds(300))
            #expect(await putAway(image, disk))
            for _ in 0..<50 where !model.state.isDone { try await Task.sleep(for: .milliseconds(100)) }
            guard case .done(let names) = model.state else { Issue.record("\(model.state)"); return }
            #expect(names == [name])
        } catch {
            _ = await putAway(image, disk)
            throw error
        }
    }

    /// Deleting a downloaded installer while its disk is still open.
    @Test func anImageThatIsOpenAsADiskSaysWhichDisk() async throws {
        let box = try Sandbox(), name = "WH-\(UUID().uuidString.prefix(6))-I", image = box.url.appendingPathComponent("an installer नोट.dmg")
        _ = try await sh("/usr/bin/hdiutil", ["create", "-size", "10m", "-fs", "APFS", "-volname", name, "-type", "UDIF", image.path])
        #expect(await FileInspector().inspect(image).findings.isEmpty)
        let disk = try #require(try await sh("/usr/bin/hdiutil", ["attach", "-noautoopen", image.path]).split(whereSeparator: \.isWhitespace).first.map(String.init))
        try #require(disk.hasPrefix("/dev/disk"))
        let findings = await FileInspector().inspect(image).findings
        #expect(await putAway(image, disk), "the test left its own disk behind")
        #expect(findings.map(Sentences.describe) == ["It's open as the disk “\(name)”. Eject that disk first."])
        guard case .eject(let url)? = findings.first?.remedy else { Issue.record("\(findings)"); return }
        #expect(url.path == "/Volumes/\(name)")
        #expect(await FileInspector().inspect(image).findings.isEmpty)
    }
    /// A hidden disk stays alone too, but not because it belongs to the Mac.
    @Test func saysTheRealReasonForLeavingADriveAlone() {
        #expect(Sentences.notEjectable(drive("Data", isInternal: true)) == "Data is part of this Mac, so it can't be ejected.")
        #expect(Sentences.notEjectable(drive("Hidden", isVisible: false)) == "Hidden is a hidden disk, so I leave it alone.")
    }
}
