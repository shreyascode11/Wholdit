import Foundation
import Testing
@testable import WholditKit

@Suite struct LsofParserTests {
    let expectedNames = ["-leading.txt", "a b.txt", "back\\slash.txt", "café.txt", "held.txt", "it's \"quoted\".txt",
                         "tab\there.txt", "two\nlines.txt", "नमस्ते.txt", "😀 party.txt"]

    @Test(arguments: ["volume-utf8.bin", "volume-c-locale.bin", "folder-deep-exit1.bin"])
    func decodesAwkwardNames(file: String) throws {
        let result = LsofParser.parse(try fixture(file))
        #expect(!result.isTruncated)
        #expect(result.processes.map(\.pid) == [88206, 88207, 88208])
        #expect(result.processes[0].command == "Python")
        #expect(result.processes[0].user == "user")
        #expect(result.processes[0].files.map(\.name) == expectedNames.map { "/Volumes/WHOLDITTEST/" + $0 })
        #expect(result.processes[0].files.allSatisfy { $0.access == "r" })
    }

    @Test func readsDescriptors() throws {
        let p = LsofParser.parse(try fixture("volume-utf8.bin")).processes
        #expect(p[1].files.map(\.descriptor) == [.mapped, .open("4")])
        #expect(p[2].files.map(\.descriptor) == [.workingFolder])
        #expect(p[2].files[0].access == nil)
    }

    @Test func readsPortsAndIgnoresExtraFields() throws {
        for f in ["port-ipv4-ipv6.bin", "port-ipv4-ipv6-with-type.bin"] {
            let p = LsofParser.parse(try fixture(f)).processes
            #expect(p.count == 1)
            #expect(p[0].files.map(\.name) == ["127.0.0.1:63858", "[::1]:63858"])
        }
    }

    @Test func emptyOutput() { #expect(LsofParser.parse(Data()).processes.isEmpty) }

    @Test func cutOffAnywhereNeverInventsAName() throws {
        let whole = try fixture("volume-utf8.bin")
        let valid = Set(LsofParser.parse(whole).processes.flatMap { $0.files.map(\.name) })
        for n in 0..<whole.count {
            for p in LsofParser.parse(whole.prefix(n)).processes {
                for f in p.files { #expect(valid.contains(f.name)) }
                #expect([88206, 88207, 88208].contains(p.pid))
            }
        }
        #expect(LsofParser.parse(whole.prefix(whole.count - 5)).isTruncated)
    }

    @Test func caretFormStaysAsPrinted() {
        // lsof prints the control byte 0x01 and the text "^A" the same way, so it can't be undone.
        let r = LsofParser.parse(Data("p1\0\nf3\0n/x/ctrl^Ax\0\n".utf8))
        #expect(r.processes[0].files[0].name == "/x/ctrl^Ax")
    }
}
