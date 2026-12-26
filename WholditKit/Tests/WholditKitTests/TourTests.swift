import Testing
@testable import WholditKit

@Suite struct TourTests {
    var texts: [String] {
        TourStep.allCases.flatMap { [$0.title, $0.text, $0.button] } + TourTopic.allCases.flatMap { [$0.name, $0.text] }
            + TourWay.allCases.flatMap { [$0.title, $0.text] } + [Labels.tourPulledTitle, Labels.tourPulledText, Labels.tourHiddenTitle, Labels.tourHiddenText]
    }
    @Test func startsWithHelloAndEndsWithSomethingToTry() {
        #expect(TourStep.allCases.first == .hello); #expect(TourStep.allCases.last == .ready); #expect(TourStep.ready.button == Labels.tryPractice)
        #expect(TourStep.hello.next == .pull); #expect(TourStep.hello.before == nil); #expect(TourStep.ready.next == nil); #expect(TourStep.ready.before == .more)
    }
    /// New people read this first, so it has to be short and without technical words.
    @Test func isShortAndPlain() {
        for text in texts {
            #expect(!text.isEmpty); #expect(text.count <= 130, "\(text)")
            for word in ["process", "PID", "mount", "Oops", "—"] { #expect(!text.contains(word), "\(text)") }
        }
    }
    @Test func theWayThroughFinderHasTheNameOfTheMenuItem() { #expect(TourWay.finder.text.contains(Labels.service)) }
    /// A full menu bar hides the icon. Then nobody should be sent to look for it.
    @Test func withoutAnIconItSaysHowToOpenWholdit() {
        #expect(Labels.tourHiddenText.contains("open Wholdit again")); #expect(!Labels.tourHiddenTitle.contains("up here"))
    }
    @Test func theDriveInTheTourIsCalledAnExample() { #expect(TourStep.pull.text.contains("example")); #expect(Labels.tourPulledText.contains("example")) }
}
