import Darwin
import Foundation
import Testing
@testable import WholditKit

@MainActor struct MoodTests {
    #if DEBUG // the samples aren't in release builds
    /// The pop belongs to a checked fix and to nothing else.
    @Test func plunkPopsOnlyForARealFix() {
        #expect(DriveModel.samples().filter { $0.model.state.mood == .popped }.map(\.name) == ["done", "done-two"])
        #expect(FileModel.samples().filter { $0.model.state.mood == .popped }.map(\.name) == ["file-free", "trash-free"])
        #expect(SleepModel.samples().filter { $0.model.state.mood == .popped }.map(\.name) == ["sleep-released", "sleep-released-left"])
        #expect(SoundModel.samples().filter { $0.model.state.mood == .popped }.map(\.name) == ["tab-paused", "tab-muted", "tab-closed", "tab-quit"])
        #expect(FocusModel.samples().filter { $0.model.state.mood == .popped }.map(\.name) == ["focus-closed"])
        #expect(HiddenModel.samples().filter { $0.model.state.mood == .popped }.map(\.name) == ["hidden-closed"])
        #expect(SensorModel.samples().filter { $0.model.state.mood == .popped }.map(\.name) == ["sensor-released", "sensor-released-left"])
        #expect(ShortcutModel.samples().filter { $0.model.state.mood == .popped }.map(\.name) == ["shortcut-released", "shortcut-released-alone"])
        #expect(NetModel.samples().filter { $0.model.state.mood == .popped }.map(\.name) == ["net-released", "net-released-quiet"])
        #expect(MemoryModel.samples().filter { $0.model.state.mood == .popped }.map(\.name) == ["memory-released"])
        #expect(HeatModel.samples().filter { $0.model.state.mood == .popped }.map(\.name) == ["heat-released", "heat-released-quiet"])
        #expect(PortModel.samples().allSatisfy { $0.model.mood != .popped }) // nothing was closed in these
    }
    @Test func moodsFitTheScreens() {
        let drives = Dictionary(uniqueKeysWithValues: DriveModel.samples().map { ($0.name, $0.model.state.mood) })
        #expect(drives["idle"] == .idle); #expect(drives["inspecting"] == .looking); #expect(drives["blocked"] == .found)
        #expect(drives["unknown"] == .sorry); #expect(drives["failed"] == .sorry); #expect(drives["waiting-force"] == .working)
        let files = Dictionary(uniqueKeysWithValues: FileModel.samples().map { ($0.name, $0.model.state.mood) })
        #expect(files["file-clear"] == .idle); #expect(files["file-locked"] == .found); #expect(files["file-system"] == .sorry); #expect(files["file-partial"] == .sorry)
        let ports = Dictionary(uniqueKeysWithValues: PortModel.samples().map { ($0.name, $0.model.mood) })
        #expect(ports["port-free"] == .idle); #expect(ports["port-held"] == .found); #expect(ports["port-unknown"] == .sorry); #expect(ports["port-restarted"] == .sorry)
    }
    #endif

    @Test func thePracticeFileWorksFromStartToFinishAndCanBeRepeated() async throws {
        for _ in 0..<2 {
            let file = try #require(Practice.make())
            let m = FileModel(); m.check([file])
            for _ in 0..<800 where m.state.isBusy { try await Task.sleep(for: .milliseconds(5)) }
            guard case .unlock(let items)? = m.state.problem?.findings.first?.remedy else { Issue.record("\(m.state)"); return }
            m.unlock(items)
            for _ in 0..<800 where m.state.isBusy { try await Task.sleep(for: .milliseconds(5)) }
            guard case .free(let url) = m.state else { Issue.record("\(m.state)"); return }
            #expect(Labels.tryDeleting(url) == Labels.practiceDone); #expect(m.state.mood == .popped)
        }
    }
}
