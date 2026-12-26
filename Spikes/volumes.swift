// M0 spike, read-only. Prints the volume keys that DETECTION.md relies on.
import Foundation
let keys: Set<URLResourceKey> = [.volumeNameKey, .volumeIsEjectableKey, .volumeIsRemovableKey, .volumeIsInternalKey,
    .volumeIsLocalKey, .volumeIsReadOnlyKey, .volumeIsRootFileSystemKey, .volumeURLKey]
for u in FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: Array(keys), options: [.skipHiddenVolumes]) ?? [] {
    guard let v = try? u.resourceValues(forKeys: keys) else { print(u.path, "unreadable"); continue }
    func s(_ b: Bool?) -> String { b.map { "\($0)" } ?? "nil" }
    print("\(u.path) ejectable=\(s(v.volumeIsEjectable)) removable=\(s(v.volumeIsRemovable)) internal=\(s(v.volumeIsInternal)) local=\(s(v.volumeIsLocal)) readOnly=\(s(v.volumeIsReadOnly)) root=\(s(v.volumeIsRootFileSystem))")
}
