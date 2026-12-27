import Foundation
import Testing
@testable import WholditKit

@Suite struct AppVersionTests {
    @Test func numbersAreComparedAsNumbers() throws {
        let inOrder = try ["0.5.0", "0.6", "0.6.1", "0.9.0", "0.10.0", "1.0", "1.0.1", "10.0.0"].map { try #require(AppVersion($0)) }
        #expect(inOrder == inOrder.sorted())
        #expect(AppVersion("1.0") == AppVersion("1.0.0"))
    }

    @Test(arguments: ["", "1", "v1.0", "1.0.0.0", "1..0", "1.0-beta", " 1.0", "1.0\n", "-1.0", "+1.0", "1.+2", "١.٠", "1.0 is out, click here", "99999.0", "1.99999999999999999999"])
    func anythingElseIsNoVersion(_ text: String) { #expect(AppVersion(text) == nil) }

    @Test func theAnswerIsOneSmallFile() {
        #expect(AppVersion(answer: Data(#"{"version": "0.6.0"}"#.utf8)) == AppVersion("0.6.0"))
        #expect(AppVersion(answer: Data(#"{"version": "0.6.0", "url": "https://example.com"}"#.utf8)) == AppVersion("0.6.0"))
        for bad in ["", "<html>Sign in to this Wi-Fi</html>", "{}", #"{"version": 0.6}"#, #"{"version": "soon"}"#] { #expect(AppVersion(answer: Data(bad.utf8)) == nil) }
        #expect(AppVersion(answer: Data((#"{"version": "0.6.0", "x": ""# + String(repeating: "a", count: 5000) + #""}"#).utf8)) == nil)
    }
}

/// Stands in for the website. No test goes online.
private actor Website {
    var answer: Result<Data, any Error>
    private(set) var asked = 0
    init(_ version: String) { answer = .success(Data(#"{"version": "\#(version)"}"#.utf8)) }
    init(failing: Bool) { answer = .failure(URLError(.notConnectedToInternet)) }
    func say(_ version: String) { answer = .success(Data(#"{"version": "\#(version)"}"#.utf8)) }
    func fail() { answer = .failure(URLError(.timedOut)) }
    func fetch() throws -> Data { asked += 1; return try answer.get() }
}

@MainActor private final class Clock { var now = Date(timeIntervalSince1970: 1_800_000_000) }

@MainActor @Suite struct UpdateModelTests {
    private let store = UserDefaults(suiteName: "wholdit.tests.\(UUID().uuidString)")!
    private let clock = Clock()
    private func model(_ site: Website, current: String = "0.6.0") -> UpdateModel {
        UpdateModel(current: current, store: store, now: { [clock] in clock.now }, fetch: { try await site.fetch() })
    }

    @Test func saysWhenThereIsANewerOne() async {
        let site = Website("0.7.0"), m = model(site)
        await m.checkNow()
        #expect(m.available == AppVersion("0.7.0"))
        #expect(m.result == .available)
    }

    @Test(arguments: ["0.6.0", "0.5.0"]) func theSameOrAnOlderOneIsNoNews(_ version: String) async {
        let m = model(Website(version))
        await m.checkNow()
        #expect(m.available == nil && m.result == .newest)
    }

    @Test func asksByItselfOnlyOnceADay() async {
        let site = Website("0.6.0"), m = model(site)
        await m.checkIfDue()
        await m.checkIfDue()
        #expect(await site.asked == 1)
        // Not after a restart either.
        let again = model(site)
        await again.checkIfDue()
        #expect(await site.asked == 1)
        clock.now += 23 * 3600
        await again.checkIfDue()
        #expect(await site.asked == 1)
        clock.now += 2 * 3600
        await again.checkIfDue()
        #expect(await site.asked == 2)
    }

    /// At login there may be no internet yet.
    @Test func afterAFailedTryItWaitsAnHour() async {
        let site = Website(failing: true), m = model(site)
        await m.checkIfDue()
        await m.checkIfDue()
        #expect(await site.asked == 1)
        #expect(m.result == nil, "Nobody asked, so nobody has to know")
        clock.now += 3601
        await m.checkIfDue()
        #expect(await site.asked == 2)
    }

    @Test func switchingItOffWhileItAsksCounts() async {
        let m = UpdateModel(current: "0.6.0", store: store, now: Date.init) { try await Task.sleep(for: .milliseconds(200)); return Data(#"{"version": "0.7.0"}"#.utf8) }
        let check = Task { await m.checkIfDue() }
        try? await Task.sleep(for: .milliseconds(50))
        m.isOn = false
        await check.value
        #expect(m.available == nil)
    }

    @Test func aClockThatWasSetBackDoesNotStopIt() async {
        let site = Website("0.6.0"), m = model(site)
        await m.checkIfDue()
        clock.now -= 400 * 24 * 3600
        await m.checkIfDue()
        #expect(await site.asked == 2)
    }

    @Test func switchedOffMeansOffline() async {
        let site = Website("0.7.0"), m = model(site)
        await m.checkNow()
        m.isOn = false
        #expect(m.available == nil)
        clock.now += 48 * 3600
        await m.checkIfDue()
        #expect(await site.asked == 1)
        let again = model(site)
        #expect(!again.isOn && again.available == nil)
        await again.checkIfDue()
        #expect(await site.asked == 1)
    }

    @Test func theButtonWorksWhileItIsSwitchedOff() async {
        let site = Website("0.7.0"), m = model(site)
        m.isOn = false
        await m.checkNow()
        #expect(await site.asked == 1)
        #expect(m.result == .available && m.available == AppVersion("0.7.0"))
    }

    @Test func switchingItOnLooksAtOnce() async {
        let site = Website("0.7.0"), m = model(site)
        m.isOn = false
        m.isOn = true
        await m.checkIfDue()
        #expect(await site.asked == 1)
    }

    @Test func aFailedCheckIsNeverUpToDate() async {
        let site = Website(failing: true), m = model(site)
        await m.checkNow()
        #expect(m.result == .failed && m.available == nil)
    }

    @Test func whatIsKnownStaysWhenTheNextCheckFails() async {
        let site = Website("0.7.0"), m = model(site)
        await m.checkNow()
        await site.fail()
        clock.now += 48 * 3600
        await m.checkIfDue()
        #expect(m.available == AppVersion("0.7.0"))
    }

    @Test func itIsRememberedUntilThePersonHasIt() async {
        let site = Website("0.7.0")
        await model(site).checkIfDue()
        #expect(model(site).available == AppVersion("0.7.0"))
        #expect(model(site, current: "0.7.0").available == nil)
    }

    @Test func aReleaseThatWasTakenBackDisappears() async {
        let site = Website("0.7.0"), m = model(site)
        await m.checkNow()
        await site.say("0.6.0")
        await m.checkNow()
        #expect(m.available == nil && model(site).available == nil)
    }

    @Test func twoClicksAskOnce() async {
        let site = Website("0.7.0"), m = model(site)
        let a = Task { await m.checkNow() }, b = Task { await m.checkNow() }
        await a.value; await b.value
        #expect(await site.asked == 1)
    }

    @Test func aBuildWithoutAVersionNeverAsks() async {
        let site = Website("0.7.0"), m = model(site, current: "")
        await m.checkIfDue()
        #expect(await site.asked == 0)
    }
}

@Suite struct GoingOnlineTests {
    /// The website is the only place Wholdit talks to. Neither address ever comes from outside.
    @Test func onlyTheWebsite() {
        for url in [UpdateCheck.versionURL, UpdateCheck.downloadURL] {
            #expect(url.scheme == "https" && url.host() == "shreyascode11.github.io" && url.path().hasPrefix("/Wholdit/"))
        }
    }

    @Test func theRequestSaysNothingAboutThePerson() {
        let request = UpdateCheck.request
        #expect(request.url?.query() == nil && request.httpBody == nil && request.httpMethod == "GET" && !request.httpShouldHandleCookies)
        #expect(request.allHTTPHeaderFields?["User-Agent"] == "Wholdit")
        #expect(request.allHTTPHeaderFields?["Accept-Language"] == "en")
        let settings = UpdateCheck.settings
        #expect(settings.httpCookieStorage == nil && settings.urlCache == nil && settings.urlCredentialStorage == nil)
    }

    /// Read from the code itself, so that a second way online can't slip in.
    @Test func onlyOneFileGoesOnline() throws {
        let root = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../..").standardizedFileURL
        let ways = /URLSession|NSURLConnection|import Network\b|import WebKit|WKWebView|CFStream|CFHTTP|NWConnection|contentsOf: *URL\(string|getaddrinfo|\bconnect\(/
        var found: Set<String> = []
        for folder in ["WholditKit/Sources", "Wholdit"] {
            let files = try #require(FileManager.default.enumerator(at: root.appending(path: folder), includingPropertiesForKeys: nil))
            for case let file as URL in files where file.pathExtension == "swift" {
                if try String(contentsOf: file, encoding: .utf8).contains(ways) { found.insert(file.lastPathComponent) }
            }
        }
        #expect(found == ["UpdateCheck.swift"])
    }
}
