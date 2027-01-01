import SwiftUI
import WholditKit

extension PanelView {
    /// Checks that only run when someone asks. They are in the menu as well, but nobody looks for "slow internet" behind three dots.
    var problemsPage: CardInfo {
        CardInfo(id: "problems", scene: SceneSpec(), headline: Labels.problems, line: Labels.problemsLine, list: AnyView(GroupSurface {
            ForEach(Problem.allCases, id: \.self) { problem in
                RowButton(name: problem.name, detail: problem.detail) { SymbolTile(symbol: problem.symbol, tint: .dark) } run: { check(problem) }
            }
        }), back: { panel.showsProblems = false })
    }

    func check(_ problem: Problem) {
        switch problem {
        case .internet: net.check()
        case .memory: memory.check()
        case .heat: heat.check()
        case .shortcuts: checkShortcuts()
        case .camera: sensors.refresh(); panel.showsSensors = true
        case .trash: files.checkTrash()
        case .hidden: hidden.refresh(); panel.showsHidden = true
        case .port: panel.showsPorts = true
        }
    }
}
