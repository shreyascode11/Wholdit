// M0 spike. Usage: eject <mount point> [none|self|selfcwd]
// Tries FileManager.unmountVolume and prints everything the error contains.
// Refuses anything that isn't a throwaway UNSTICKTEST volume.
import Foundation

let args = CommandLine.arguments
guard args.count >= 2 else { print("usage: eject <mount> [none|self|selfcwd]"); exit(2) }
let url = URL(fileURLWithPath: args[1])
let name = (try? url.resourceValues(forKeys: [.volumeNameKey]))?.volumeName ?? "?"
guard name.hasPrefix("UNSTICKTEST"), url.path.hasPrefix("/Volumes/UNSTICKTEST") else {
    print("refused: \(name) is not a test volume"); exit(2)
}
let hold = args.count > 2 ? args[2] : "none"
var handle: FileHandle?
if hold == "self" { handle = FileHandle(forReadingAtPath: url.path + "/held.txt"); print("holding:", handle != nil) }
if hold == "selfcwd" { print("cwd:", FileManager.default.changeCurrentDirectoryPath(url.path)) }
print("my pid:", getpid())

func dump(_ e: NSError, _ indent: String = "") {
    print("\(indent)domain=\(e.domain) code=\(e.code)")
    print("\(indent)description=\(e.localizedDescription)")
    for (k, v) in e.userInfo {
        if let u = v as? NSError { print("\(indent)[\(k)] ->"); dump(u, indent + "    ") }
        else { print("\(indent)[\(k)] = \(v)  (\(type(of: v)))") }
    }
}
let start = Date()
FileManager.default.unmountVolume(at: url, options: [.allPartitionsAndEjectDisk, .withoutUI]) { error in
    print(String(format: "took %.3fs, main thread: %@", Date().timeIntervalSince(start), "\(Thread.isMainThread)"))
    if let error { dump(error as NSError) } else { print("RESULT: no error (ejected)") }
    _ = handle
    exit(error == nil ? 0 : 1)
}
DispatchQueue.main.asyncAfter(deadline: .now() + 40) { print("RESULT: timed out after 40s"); exit(3) }
dispatchMain()
