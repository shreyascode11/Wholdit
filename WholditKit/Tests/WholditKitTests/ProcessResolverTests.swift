import Foundation
import Testing
@testable import WholditKit

@Suite struct ProcessResolverTests {
    let chrome = "/Applications/Google Chrome.app"
    let code = "/Applications/Visual Studio Code.app"

    func resolver(_ s: [ProcessSnapshot], _ apps: [pid_t: AppInfo] = [:]) -> ProcessResolver {
        ProcessResolver(processes: FakeProcesses(s), apps: FakeApps(apps), guard: ProcessGuard(userID: 501, ownPID: 999))
    }
    func app(_ name: String, _ path: String, regular: Bool = true) -> AppInfo { AppInfo(name: name, bundlePath: path, isRegular: regular) }

    @Test func helperBecomesItsApp() throws {
        let r = resolver([snap("\(chrome)/Contents/MacOS/Google Chrome", pid: 10),
                          snap("\(chrome)/Contents/Frameworks/X.framework/Helpers/Google Chrome Helper (Renderer).app/Contents/MacOS/Google Chrome Helper (Renderer)", pid: 11, parent: 10)],
                         [10: app("Google Chrome", chrome)])
        let p = try #require(r.resolve(11))
        #expect(p.displayName == "Google Chrome"); #expect(p.kind == .app); #expect(p.quitTarget?.pid == 10)
    }
    @Test func helperWithAnAppEntryOfItsOwnStillBecomesItsApp() throws {
        let h = "\(chrome)/Contents/Helpers/Google Chrome Helper (Aperitif).app"
        let r = resolver([snap("\(chrome)/Contents/MacOS/Google Chrome", pid: 10), snap("\(h)/Contents/MacOS/H", pid: 11, parent: 10)],
                         [10: app("Google Chrome", chrome), 11: app("Google Chrome Helper (Aperitif)", h, regular: false)])
        #expect(r.resolve(11)?.displayName == "Google Chrome")
    }
    @Test func pythonServerInAnEditorIsNotTheEditor() throws {
        // The real chain from FINDINGS.md.
        let r = resolver([snap("\(code)/Contents/MacOS/Code", pid: 1000), snap("/bin/zsh", pid: 1001, parent: 1000),
                          snap("/Library/Frameworks/Python.framework/Versions/3.13/Resources/Python.app/Contents/MacOS/Python", pid: 1002, parent: 1001)],
                         [1000: app("Code", code)])
        let p = try #require(r.resolve(1002))
        #expect(p.displayName == "Python"); #expect(p.kind == .devTool)
        #expect(p.quitTarget?.pid == 1002); #expect(p.host?.name == "Visual Studio Code")
    }
    @Test func shellIsHostedByTerminalThroughRootLogin() throws {
        let t = "/System/Applications/Utilities/Terminal.app"
        let r = resolver([snap("\(t)/Contents/MacOS/Terminal", pid: 20), snap("/usr/bin/login", pid: 21, parent: 20, uid: 0), snap("/bin/zsh", pid: 22, parent: 21)],
                         [20: app("Terminal", t)])
        let p = try #require(r.resolve(22))
        #expect(p.kind == .shell); #expect(p.host?.name == "Terminal"); #expect(p.quitTarget == nil)
    }
    @Test func unknownToolIsNotBlamedOnItsParent() throws {
        let r = resolver([snap("\(code)/Contents/MacOS/Code", pid: 1000), snap("/opt/homebrew/bin/mytool", pid: 1003, parent: 1000)], [1000: app("Code", code)])
        let p = try #require(r.resolve(1003))
        #expect(p.displayName == "mytool"); #expect(p.kind == .unknown)
    }
    @Test func helperWithoutARunningOwnerHasNothingToQuit() throws {
        let p = try #require(resolver([snap("\(chrome)/Contents/Helpers/crashpad", pid: 30)]).resolve(30))
        #expect(p.displayName == "Google Chrome"); #expect(p.quitTarget == nil)
    }
    /// macOS itself starts some helpers of an app, so the app isn't their parent.
    @Test func helperStartedByMacOSBelongsToTheOnlyRunningCopy() throws {
        let xpc = snap("\(chrome)/Contents/XPCServices/Reader.xpc/Contents/MacOS/Reader", pid: 31), main = snap("\(chrome)/Contents/MacOS/Google Chrome", pid: 10), second = snap("\(chrome)/Contents/MacOS/Google Chrome", pid: 12)
        #expect(resolver([xpc, main], [10: app("Google Chrome", chrome)]).resolve(31)?.quitTarget?.pid == 10)
        #expect(resolver([xpc, main, second], [10: app("Google Chrome", chrome), 12: app("Google Chrome", chrome)]).resolve(31)?.quitTarget == nil, "two copies run, and we can't tell whose it is")
        #expect(resolver([xpc, main], [10: app("Google Chrome", "/Users/x/Google Chrome.app")]).resolve(31)?.quitTarget == nil, "another copy on the disk")
        #expect(resolver([xpc, snap("\(chrome)/Contents/MacOS/Google Chrome", pid: 10, uid: 502)], [10: app("Google Chrome", chrome)]).resolve(31)?.quitTarget == nil, "another user's")
    }
    /// Paths as macOS 27.2 gave them for an app that was put in the Trash while it was running.
    @Test func anAppThatWasTrashedWhileItRunsCanStillBeQuit() throws {
        let trash = "/Users/user/.Trash/WholditTest.app"
        let p = try #require(resolver([snap("\(trash)/Contents/MacOS/WholditTest", pid: 80)], [80: app("WholditTest", "/private/tmp/WholditTest.app")]).resolve(80))
        #expect(p.displayName == "WholditTest"); #expect(p.quitTarget?.pid == 80)
        let helper = "\(trash)/Contents/Frameworks/Helper.app/Contents/MacOS/Helper"
        #expect(resolver([snap(helper, pid: 81)], [81: app("Helper", "/private/tmp/WholditTest.app/Contents/Frameworks/Helper.app")]).resolve(81)?.quitTarget == nil, "a helper isn't the app")
    }
    @Test func systemNamesOnlyForRealSystemPaths() throws {
        let r = resolver([snap("/System/Library/Frameworks/CoreServices.framework/Frameworks/Metadata.framework/Support/mds", pid: 40, uid: 0), snap("/Users/user/bin/mds", pid: 41)])
        #expect(r.resolve(40)?.displayName == "Spotlight"); #expect(r.resolve(40)?.kind == .system)
        #expect(r.resolve(41)?.displayName == "mds"); #expect(r.resolve(41)?.kind == .unknown)
    }
    @Test func protectedProcessesHaveNothingToQuit() throws {
        let f = "/System/Library/CoreServices/Finder.app"
        let p = try #require(resolver([snap("\(f)/Contents/MacOS/Finder", pid: 50)], [50: app("Finder", f)]).resolve(50))
        #expect(p.displayName == "Finder"); #expect(p.kind == .system); #expect(p.quitTarget == nil)
    }
    /// Seen on macOS 27.2: macOS may not list an invisible copy as an app, while the normal one runs next to it.
    @Test func anInvisibleCopyIsNeverMistakenForTheNormalOne() throws {
        let main = "\(chrome)/Contents/MacOS/Google Chrome", helper = "\(chrome)/Contents/Frameworks/X.framework/Helpers/H.app/Contents/MacOS/H"
        let processes = FakeProcesses([snap(main, pid: 10), snap(main, pid: 12), snap(helper, pid: 13, parent: 12)], arguments: [10: [main, "--no-startup-window"], 12: [main, "--headless=new"]])
        for apps in [[10: app("Google Chrome", chrome)], [10: app("Google Chrome", chrome), 12: app("Google Chrome", chrome)]] as [[pid_t: AppInfo]] {
            let r = ProcessResolver(processes: processes, apps: FakeApps(apps), guard: ProcessGuard(userID: 501, ownPID: 999))
            #expect(r.resolve(12)?.quitTarget?.pid == 12); #expect(r.resolve(13)?.quitTarget?.pid == 12, "a helper belongs to the copy that started it")
            #expect(r.resolve(10)?.quitTarget?.pid == 10)
        }
    }
    @Test func parentLoopEnds() {
        #expect(resolver([snap("/a/x", pid: 60, parent: 61), snap("/a/y", pid: 61, parent: 60)]).resolve(60)?.displayName == "x")
    }
    @Test func goneProcessIsNil() { #expect(resolver([]).resolve(70) == nil) }

    @Test func helpersOfOneAppAreOneBlocker() async throws {
        let r = resolver([snap("\(chrome)/Contents/MacOS/Google Chrome", pid: 10), snap("\(chrome)/Contents/Helpers/A", pid: 11, parent: 10), snap("\(chrome)/Contents/Helpers/B", pid: 12, parent: 10)],
                         [10: app("Google Chrome", chrome)])
        let files = [11, 12].map { OpenFileProcess(pid: $0, command: "H", user: "user", files: [OpenFile(descriptor: .open("3"), access: "r", name: "/Volumes/X/\($0).mp4")]) }
        let b = BlockerBuilder(resolver: r).blockers(from: files)
        #expect(b.count == 1); #expect(b[0].processes.count == 2); #expect(b[0].evidence.count == 2); #expect(b[0].quitTarget?.pid == 10)
    }
    @Test func projectNameSkipsRootAndHome() {
        #expect(BlockerBuilder.projectName(workingFolder: "/Users/user/code/shop", home: "/Users/user") == "shop")
        #expect(BlockerBuilder.projectName(workingFolder: "/", home: "/Users/user") == nil)
        #expect(BlockerBuilder.projectName(workingFolder: "/Users/user/", home: "/Users/user") == nil)
    }
}
