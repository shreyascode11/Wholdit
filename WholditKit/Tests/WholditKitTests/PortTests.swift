import Darwin
import Foundation
import Testing
@testable import WholditKit

struct FakeScanner: OpenFileScanning {
    var result = ScanResult(processes: [], status: .finished)
    var folders: [pid_t: String] = [:]
    func file(_ url: URL) async -> ScanResult { result }
    func folder(_ url: URL) async -> ScanResult { result }
    func volumes(_ mountPoints: [URL]) async -> ScanResult { result }
    func port(_ port: UInt16) async -> ScanResult { result }
    func listeners() async -> ScanResult { result }
    func workingFolders(of pids: [pid_t]) async -> [pid_t: String] { folders.filter { pids.contains($0.key) } }
    func trash() async -> ScanResult { result }
}
struct FakeProbe: PortProbing { let state: PortAvailability; func state(of port: UInt16) -> PortAvailability { state } }

final class StepScanner: OpenFileScanning, @unchecked Sendable {
    private let lock = NSLock(); private var steps: [ScanResult]
    init(_ s: [ScanResult]) { steps = s }
    private func next() -> ScanResult { lock.withLock { steps.count > 1 ? steps.removeFirst() : steps[0] } }
    func file(_ url: URL) async -> ScanResult { next() }
    func folder(_ url: URL) async -> ScanResult { next() }
    func volumes(_ mountPoints: [URL]) async -> ScanResult { next() }
    func port(_ port: UInt16) async -> ScanResult { next() }
    func listeners() async -> ScanResult { ScanResult(processes: [], status: .finished) }
    func workingFolders(of pids: [pid_t]) async -> [pid_t: String] { [:] }
    func trash() async -> ScanResult { next() }
}
final class StepProbe: PortProbing, @unchecked Sendable {
    private let lock = NSLock(); private var steps: [PortAvailability]
    init(_ s: [PortAvailability]) { steps = s }
    func state(of port: UInt16) -> PortAvailability { lock.withLock { steps.count > 1 ? steps.removeFirst() : steps[0] } }
}

@Suite(.timeLimit(.minutes(1))) struct PortTests {
    func inspector(scan: ScanResult = ScanResult(processes: [], status: .finished), netstat: Data = Data(), probe: any PortProbing, processes: [ProcessSnapshot] = [],
                   apps: [pid_t: AppInfo] = [:], folders: [pid_t: String] = [:], arguments: [pid_t: [String]] = [:], services: Set<String> = []) -> PortInspector {
        let fake = FakeProcesses(processes, arguments: arguments)
        let resolver = ProcessResolver(processes: fake, apps: FakeApps(apps), guard: ProcessGuard(userID: 501, ownPID: 999))
        return PortInspector(scanner: FakeScanner(result: scan, folders: folders),
                             runner: FakeRunner { _, _ in CommandOutput(outcome: .exited(0), stdout: netstat, stderr: Data()) },
                             resolver: resolver, probe: probe, isHomebrewService: { services.contains($0) }, now: { Date(timeIntervalSince1970: 1000 + 3 * 3600 + 60) })
    }
    func row(_ pid: pid_t, _ names: String...) -> OpenFileProcess {
        OpenFileProcess(pid: pid, command: "x", user: "user", files: names.map { OpenFile(descriptor: .open("3"), access: nil, name: $0) })
    }
    func scan(_ rows: OpenFileProcess...) -> ScanResult { ScanResult(processes: rows, status: .finished) }
    func ask(_ port: UInt16, scan: ScanResult = ScanResult(processes: [], status: .finished), netstat: Data = Data(), probe: PortAvailability,
             processes: [ProcessSnapshot] = [], folders: [pid_t: String] = [:]) async -> (PortReport, [String]) {
        let r = await inspector(scan: scan, netstat: netstat, probe: FakeProbe(state: probe), processes: processes, folders: folders).check(port)
        return (r, r.holders.map { Sentences.describe($0, port: port) } + [Sentences.completeness(r)].compactMap { $0 })
    }

    /// Seen for real: netstat printed nothing and reported success, and port 5432 was called free.
    @Test func silentToolsNeverMakeABusyPortFree() async {
        let (d, text) = await ask(5432, probe: .taken)
        #expect(d.availability == .taken); #expect(d.holders.isEmpty)
        #expect(text == ["Something is using port 5432, but macOS won't show me what."])
    }
    @Test func onlyTheProbeMakesAPortFree() async {
        #expect(await ask(5432, probe: .free).1 == ["Port 5432 is free."])
        #expect(await ask(5432, probe: .unsure).1.allSatisfy { !$0.contains("is free") })
    }
    @Test func netstatNamesAnotherUsersProcessButItCantBeQuit() async throws {
        let (d, text) = await ask(5432, netstat: try fixture("netstat-listeners.txt"), probe: .taken, processes: [snap("/Library/PostgreSQL/18/bin/postgres", pid: 629, uid: 502)])
        #expect(text == ["Port 5432 is held by postgres, running for 3 hours."])
        #expect(d.holders[0].advice == .otherUser); #expect(d.holders[0].blocker.quitTarget == nil)
    }
    @Test func ownerThatVanishedIsCheckedAgain() async {
        let scan = ScanResult(processes: [OpenFileProcess(pid: 77, command: "node", user: "user", files: [])], status: .finished)
        #expect(await ask(3000, scan: scan, probe: .taken).1 == ["Something is using port 3000, but macOS won't show me what."])
        #expect(await ask(3000, scan: scan, probe: .free).1 == ["Port 3000 is free."])
    }
    @Test func serverIsNamedWithItsProject() async {
        let scan = ScanResult(processes: [OpenFileProcess(pid: 77, command: "node", user: "user", files: [])], status: .finished)
        let (_, text) = await ask(3000, scan: scan, probe: .taken, processes: [snap("/opt/homebrew/bin/node", pid: 77)], folders: [77: "/Users/user/code/shop"])
        #expect(text == ["Port 3000 is held by Node, from `shop`, running for 3 hours."])
    }
    // MARK: Who gets a button

    @Test func ipv4AndIpv6AreOneEntryAndToolsComeFirst() async {
        let code = "/Applications/Visual Studio Code.app"
        let list = await inspector(scan: scan(row(10, "127.0.0.1:9000"), row(77, "127.0.0.1:3000", "[::1]:3000", "*:3001"), row(50, "*:7000", "*:5000")), probe: FakeProbe(state: .taken),
                                   processes: [snap("\(code)/Contents/MacOS/Code", pid: 10), snap("/opt/homebrew/bin/node", pid: 77), snap("/System/Library/CoreServices/ControlCenter.app/Contents/MacOS/ControlCenter", pid: 50)],
                                   apps: [10: AppInfo(name: "Code", bundlePath: code, isRegular: true)], folders: [77: "/Users/user/code/shop"]).list()
        #expect(list.mine.map(\.port) == [3000, 3001, 9000])
        #expect(list.mine[0].holders.count == 1); #expect(list.mine[0].holders[0].blocker.project == "shop")
        #expect(list.system.map(\.port) == [5000, 7000])
    }
    @Test func airPlayPointsToSettingsOnlyOnItsPorts() async {
        let cc = [snap("/System/Library/CoreServices/ControlCenter.app/Contents/MacOS/ControlCenter", pid: 50)]
        for (port, want) in [(UInt16(5000), PortAdvice.airPlay), (7000, .airPlay), (6000, .system)] {
            let r = await inspector(scan: scan(row(50, "*:\(port)")), probe: FakeProbe(state: .taken), processes: cc).check(port)
            #expect(r.holders.map(\.advice) == [want]); #expect(r.holders[0].blocker.quitTarget == nil)
        }
    }
    @Test func containersAreExplainedAndNeverQuit() async {
        let docker = "/Applications/Docker.app/Contents/MacOS/com.docker.backend"
        for (process, arguments) in [(snap(docker, pid: 60), []), (snap("/opt/homebrew/bin/limactl", pid: 60), []),
                                     (snap("/usr/bin/ssh", pid: 60), ["ssh", "-F", "/Users/user/.colima/_lima/colima/ssh.config", "lima-colima"])] {
            let r = await inspector(scan: scan(row(60, "*:8080")), probe: FakeProbe(state: .taken), processes: [process], arguments: [60: arguments]).check(8080)
            #expect(r.holders.map(\.advice) == [.container]); #expect(r.holders[0].blocker.quitTarget == nil)
        }
        for (path, app) in [("/opt/homebrew/Cellar/podman/5.6.0/libexec/podman/gvproxy", "Podman"), ("/Applications/Podman Desktop.app/Contents/MacOS/Podman Desktop", "Podman Desktop"), ("/usr/local/bin/colima", "Colima"),
                            ("/opt/homebrew/bin/limactl", "Colima or Lima"), ("/opt/other/vfkit", "the app that runs it"), ("/Applications/Rancher Desktop.app/Contents/Resources/x", "Rancher Desktop")] {
            let r = await inspector(scan: scan(row(60, "*:8080")), probe: FakeProbe(state: .taken), processes: [snap(path, pid: 60)]).check(8080)
            #expect(r.holders.map(\.advice) == [.container], "\(path)"); #expect(r.holders[0].blocker.quitTarget == nil); #expect(Sentences.describe(r.holders[0], port: 8080).hasSuffix("Stop it in \(app)."), "\(path)")
        }
        // An ordinary ssh tunnel is the user's own business.
        let own = await inspector(scan: scan(row(60, "*:8080")), probe: FakeProbe(state: .taken), processes: [snap("/usr/bin/ssh", pid: 60)], arguments: [60: ["ssh", "-L", "8080:x:80", "host"]]).check(8080)
        #expect(own.holders.map(\.advice) == [.quit])
    }
    @Test func theColimaTunnelIsRefusedByTheActionsToo() async {
        let id = identity("/usr/bin/ssh", pid: 60); let apps = FakeApps()
        let a = ProcessActions(processes: FakeProcesses([ProcessSnapshot(identity: id, parentPID: 1)], arguments: [60: ["ssh", "-F", "/Users/user/.colima/x"]]), apps: apps, guard: ProcessGuard(userID: 501, ownPID: 999), now: { .zero })
        await #expect(throws: ProcessActionError.refused(.containerEngine)) { try await a.askToQuit(id) }
        #expect(apps.sent.isEmpty)
    }
    @Test func homebrewServiceGetsItsCommandNotAKill() async {
        let mysql = "/opt/homebrew/Cellar/mysql/26.7.0_4/bin/mysqld"
        let r = await inspector(scan: scan(row(60, "127.0.0.1:3306")), probe: FakeProbe(state: .taken), processes: [snap(mysql, pid: 60)], services: ["mysql"]).check(3306)
        #expect(r.holders.map(\.advice) == [.brewService("mysql")]); #expect(Labels.command(r.holders[0].advice) == "brew services stop mysql")
        let byHand = await inspector(scan: scan(row(60, "127.0.0.1:3306")), probe: FakeProbe(state: .taken), processes: [snap(mysql, pid: 60)]).check(3306)
        #expect(byHand.holders.map(\.advice) == [.quit])
    }
    @Test func bothHomebrewFileNamesAreKnownAndOddNamesAreNot() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("wholdit-agents-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true); defer { try? FileManager.default.removeItem(at: folder) }
        for n in ["homebrew.mxcl.postgresql@16.plist", "sh.brew.mysql.plist"] { try Data().write(to: folder.appendingPathComponent(n)) }
        #expect(HomebrewServices.isService("postgresql@16", agents: folder.path)); #expect(HomebrewServices.isService("mysql", agents: folder.path))
        #expect(!HomebrewServices.isService("redis", agents: folder.path))
        #expect(HomebrewServices.formula(in: "/opt/homebrew/Cellar/mysql/26.7.0_4/bin/mysqld") == "mysql"); #expect(HomebrewServices.formula(in: "/usr/local/Cellar/redis/8/bin/redis-server") == "redis")
        #expect(HomebrewServices.formula(in: "/Users/x/Cellar/mysql/1/bin/mysqld") == nil); #expect(HomebrewServices.formula(in: "/opt/homebrew/Cellar/a;rm -rf ~/1/bin/x") == nil)
    }
    @Test func workersShareOneEntryWithTheirParent() async {
        let r = await inspector(scan: scan(row(71, "*:8000"), row(70, "*:8000"), row(72, "*:8000")), probe: FakeProbe(state: .taken),
                                processes: [snap("/opt/x/python3", pid: 70), snap("/opt/x/python3", pid: 71, parent: 70), snap("/opt/x/python3", pid: 72, parent: 70)]).check(8000)
        #expect(r.holders.count == 1); #expect(r.holders[0].blocker.quitTarget?.pid == 70)
    }

    // MARK: Freeing

    @MainActor func model(_ steps: [ScanResult], probe: [PortAvailability], processes: [ProcessSnapshot], quitter: FakeQuitter = FakeQuitter()) -> PortModel {
        let resolver = ProcessResolver(processes: FakeProcesses(processes), apps: FakeApps(), guard: ProcessGuard(userID: 501, ownPID: 999))
        let inspector = PortInspector(scanner: StepScanner(steps), runner: FakeRunner { _, _ in CommandOutput(outcome: .exited(0), stdout: Data(), stderr: Data()) }, resolver: resolver,
                                      probe: StepProbe(probe), isHomebrewService: { _ in false }, now: Date.init)
        return PortModel(inspector: inspector, quitter: quitter, rechecks: [.milliseconds(1), .milliseconds(1)])
    }
    @MainActor func settle(_ m: PortModel, until done: (PortState) -> Bool) async throws {
        for _ in 0..<600 { if done(m.state) { return }; try await Task.sleep(for: .milliseconds(5)) }
        Issue.record("stuck in \(m.state)")
    }
    let node = snap("/opt/homebrew/bin/node", pid: 77), none = ScanResult(processes: [], status: .finished)

    @Test @MainActor func freedOnlyAfterTwoCleanChecks() async throws {
        let q = FakeQuitter(), m = model([scan(row(77, "*:3000")), none], probe: [.free], processes: [node], quitter: q)
        m.check(3000); try await settle(m) { $0.report != nil }
        m.quit(try #require(m.state.report?.holders.first)); try await settle(m) { $0.isFree }
        #expect(q.log == ["ask 77"]); #expect(Labels.announcement(m.state) == "Port 3000 is free."); #expect(m.mood == .popped)
        m.check(3000); try await settle(m) { $0.isFree }; #expect(m.mood == .idle) // free, but not thanks to us
    }
    @Test @MainActor func aRestartIsReportedEvenWhenItComesLate() async throws {
        let again = snap("/opt/homebrew/bin/node", pid: 90, parent: 80), nodemon = snap("/opt/homebrew/bin/node", pid: 80)
        let m = model([scan(row(77, "*:3000")), none, scan(row(90, "*:3000"))], probe: [.free, .taken], processes: [node, again, nodemon])
        m.check(3000); try await settle(m) { $0.report != nil }
        m.quit(try #require(m.state.report?.holders.first)); try await settle(m) { $0.report?.note != nil }
        #expect(m.state.report?.note == "Port 3000 was freed, but something restarted it. It was started by Node."); #expect(!m.state.isFree); #expect(m.mood == .sorry)
    }
    @Test @MainActor func anotherProgramTakingItIsNotCalledARestart() async throws {
        let m = model([scan(row(77, "*:3000")), scan(row(91, "*:3000"))], probe: [.taken], processes: [node, snap("/opt/x/ruby", pid: 91)])
        m.check(3000); try await settle(m) { $0.report != nil }
        m.quit(try #require(m.state.report?.holders.first)); try await settle(m) { $0.report?.note != nil }
        #expect(m.state.report?.note == "Port 3000 was freed, but Ruby took it.")
    }
    @Test @MainActor func aSecondHolderIsNotCalledARestart() async throws {
        let other = snap("/opt/x/ruby", pid: 91)
        let m = model([scan(row(77, "127.0.0.1:3000"), row(91, "[::1]:3000")), scan(row(91, "[::1]:3000"))], probe: [.taken], processes: [node, other])
        m.check(3000); try await settle(m) { $0.report?.holders.count == 2 }
        m.quit(try #require(m.state.report?.holders.first)); try await settle(m) { $0.report?.note != nil }
        #expect(m.state.report?.note == "Node is closed, but something else still holds port 3000.")
    }
    @Test @MainActor func oldConnectionsAreNotCalledFreeOrBusy() async throws {
        let m = model([scan(row(77, "*:3000")), none], probe: [.unsure], processes: [node])
        m.check(3000); try await settle(m) { $0.report != nil }
        m.quit(try #require(m.state.report?.holders.first)); try await settle(m) { if case .clearing = $0 { true } else { false } }
        #expect(!m.state.isFree)
    }
    @Test @MainActor func forceIsOnlyPossibleAfterWaiting() async throws {
        let q = FakeQuitter(exitsAfterWaits: 1000), m = model([scan(row(77, "*:3000"))], probe: [.taken], processes: [node], quitter: q)
        m.check(3000); try await settle(m) { $0.report != nil }
        let h = try #require(m.state.report?.holders.first)
        m.forceQuit(h, userConfirmed: true); #expect(q.log.isEmpty)
        m.quit(h); try await settle(m) { $0.waitStage == .canForce }
        m.forceQuit(h, userConfirmed: false); #expect(q.log == ["ask 77"])
        m.forceQuit(h, userConfirmed: true); try await settle(m) { $0.waitStage == nil }
        #expect(q.log == ["ask 77", "force 77 true"])
    }
    @Test @MainActor func typedPorts() {
        let m = model([none], probe: [.free], processes: [])
        for bad in ["", "0", "65536", "-1", "abc", "80 80", "3000;ls"] { #expect(!m.check(typed: bad), "\(bad)"); #expect(m.typedError != nil) }
        for good in ["3000", " 65535 ", "1", ":8080"] { #expect(m.check(typed: good), "\(good)"); #expect(m.typedError == nil) }
    }
    @Test func runningTimes() {
        for (s, want) in [(5.0, "less than a minute"), (60, "1 minute"), (3599, "59 minutes"), (3600, "1 hour"), (90_000, "1 day"), (200_000, "2 days")] { #expect(Sentences.duration(s) == want) }
    }

    @Test func hostileNamesCantAddLines() {
        #expect(Sentences.clean("a\nPort 1 is free.\u{202E}x") == "a Port 1 is free. x")
        #expect(Sentences.clean("नमस्ते 😀 👨‍👩‍👧") == "नमस्ते 😀 👨‍👩‍👧")
    }

    /// Real sockets on a port macOS picks. A listener must be seen every time, at once.
    /// "Free" may take a moment: a process that other tests start can briefly hold a copy of the socket.
    /// A port that stays "unsure" has someone else's live connection on it, so try another.
    @Test(arguments: [true, false]) func probeSeesARealListener(loopbackOnly: Bool) async throws {
        for _ in 0..<5 {
            let (s, port) = try listener(loopbackOnly: loopbackOnly)
            let during = PortProbe().state(of: port)
            close(s)
            #expect(during == .taken)
            for _ in 0..<50 {
                if PortProbe().state(of: port) == .free { return }
                try await Task.sleep(for: .milliseconds(20))
            }
        }
        Issue.record("no port became free after its listener closed")
    }

    func listener(loopbackOnly: Bool) throws -> (Int32, UInt16) {
        let s = socket(AF_INET, SOCK_STREAM, 0)
        var a = sockaddr_in(); a.sin_len = 16; a.sin_family = UInt8(AF_INET); a.sin_addr.s_addr = loopbackOnly ? UInt32(0x7F00_0001).bigEndian : 0
        var n = socklen_t(16)
        let ok = withUnsafeMutablePointer(to: &a) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(s, $0, 16) == 0 && listen(s, 1) == 0 && getsockname(s, $0, &n) == 0 } }
        try #require(ok)
        return (s, UInt16(bigEndian: a.sin_port))
    }

    /// A real server on a port macOS picks, started here. The parent restarts it when it dies.
    @Test @MainActor func realServerIsNamedFreedAndItsRestartIsNoticed() async throws {
        let server = "import socket,sys,time\ns=socket.socket()\ns.setsockopt(socket.SOL_SOCKET,socket.SO_REUSEADDR,1)\ns.bind(('127.0.0.1',int(sys.argv[1])))\ns.listen()\nprint(s.getsockname()[1],flush=True)\ntime.sleep(50)"
        let keeper = "import subprocess,sys,signal\np=None\ndef stop(*a):\n p and p.kill()\n sys.exit()\nsignal.signal(signal.SIGTERM,stop)\nport='0'\nwhile True:\n p=subprocess.Popen([sys.executable,'-c',sys.argv[1],port],stdout=subprocess.PIPE)\n port=p.stdout.readline().decode().strip()\n print(port,flush=True)\n p.wait()"
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("wholdit-shop-\(UUID().uuidString.prefix(6))")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true); defer { try? FileManager.default.removeItem(at: folder) }
        for (code, restarts) in [([server, "0"], false), ([keeper, server], true)] {
            let child = Process(), pipe = Pipe()
            child.executableURL = URL(fileURLWithPath: "/usr/bin/python3"); child.arguments = ["-c"] + code; child.standardOutput = pipe; child.currentDirectoryURL = folder
            try child.run(); defer { if child.isRunning { child.terminate() } }
            let line = await Task.detached { String(decoding: pipe.fileHandleForReading.availableData, as: UTF8.self) }.value
            let port = try #require(line.split(separator: "\n").first.flatMap { UInt16($0) })
            let m = PortModel(); m.check(port); try await settle(m) { $0.report != nil }
            let h = try #require(m.state.report?.holders.first)
            #expect(h.blocker.displayName == "Python"); #expect(h.blocker.project == folder.lastPathComponent); #expect(h.advice == .quit)
            #expect(h.startedAt.map { abs($0.timeIntervalSinceNow) < 30 } == true)
            m.quit(h)
            for _ in 0..<150 { if m.state.isFree || m.state.report?.note != nil { break }; try await Task.sleep(for: .milliseconds(50)) }
            if restarts { #expect(m.state.report?.note?.contains("restarted it") == true, "\(m.state)") } else { #expect(m.state.isFree, "\(m.state)") }
        }
    }
}
