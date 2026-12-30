import Testing
@testable import WholditKit

/// The page behind "Something else?" on the first screen.
@Suite struct ProblemTests {
    @Test func everyProblemIsSaidLikeAPersonWould() {
        let names = Problem.allCases.map(\.name)
        #expect(Set(names).count == names.count)
        for problem in Problem.allCases {
            #expect(problem.name.count <= 32, "it has one line at the smallest window: \(problem.name)"); #expect(problem.detail.count <= 44, "\(problem.detail)")
            for word in ["process", "PID", "EADDRINUSE", "Secure", "—"] { #expect(!(problem.name + problem.detail).contains(word), "\(problem)") }
        }
    }
    @Test func theTrashHasTheNameThatFinderGivesIt() { #expect(Problem.trash.name.contains(Trash.name)) }
    @Test func whatMostPeopleHaveComesFirstAndDevelopersLast() { #expect(Problem.allCases.first == .internet); #expect(Problem.allCases.last == .port) }
}
