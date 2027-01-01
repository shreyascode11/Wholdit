# Fixtures

Real output from macOS 27.2.1, lsof 4.91, unless a line says otherwise. Only the user name, private paths and the test volume's name were replaced (the volume was renamed with the project, at the same length). `.bin` files contain NUL bytes, so don't open and save them in a text editor.

| File | Command (`lsof -n -P -w` plus) | Exit |
|---|---|---|
| `volume-utf8.bin` | `-F0pcLfan -- /Volumes/WHOLDITTEST`, `LC_ALL=en_US.UTF-8` | 0 |
| `volume-c-locale.bin` | The same with an empty environment | 0 |
| `folder-deep-exit1.bin` | `-F0pcLfan +D /Volumes/WHOLDITTEST` | **1**, with empty stderr |
| `missing-path.stderr.txt` | stderr for a path that doesn't exist; stdout was empty | 1 |
| `port-ipv4-ipv6.bin` | `-F0pcLfn -iTCP:<port> -sTCP:LISTEN` | 0 |
| `port-ipv4-ipv6-with-type.bin` | The same with the `t` field | 0 |
| `netstat-listeners.txt` | `netstat -anv -p tcp`, filtered to a few listeners | 0 |
| `netstat-macos15.txt` | The same on macOS 15.8.3, on one of GitHub's computers | 0 |
| `power-claims.plist` | Not lsof: the answer of `IOPMCopyAssertionsByProcess`, with a `caffeinate -di` and an `afplay` running. A device address was replaced | |
| `pmset.txt` | Not lsof: `pmset -g` | 0 |
| `sensor-log.ndjson` | Not lsof: `log show` for the camera, microphone and screen lights during and after a call, only the fields we read. The times were moved and the names of the apps replaced | 0 |
| `ioreg-secure-input-on.plist`, `ioreg-secure-input-off.plist` | Not lsof: `ioreg -a -w 0 -d 1 -k IOConsoleUsers` with Secure Input on and off. Cut to the part about the session, and the user's name and identifiers replaced | 0 |
| `nettop-download.csv` | Not lsof: `nettop -P -x -n -d -s 5 -L 2 -t external -J bytes_in,bytes_out` during a download. Only some of the lines | 0 |
| `nettop-names.csv` | The same without `-t external`, with small test programs that have strange names. Only their lines | 0 |
| `top-quiet.txt`, `top-busy.txt`, `top-build.txt` | Not lsof: `top -l 2 -s 5 -stats pid,cpu` on a quiet Mac (10% busy), with two busy test programs (45%), and during a build (63%) | 0 |
| `top-one-sample.txt` | The same with `-l 1` | 0 |
| `top-memory.txt` | Not lsof: `top -l 1 -stats pid,mem` on a Mac with 16 GB and normal memory pressure | 0 |
| `top-names.txt` | The same with `command`, and small test programs that have strange names. Only their lines | 0 |

The names on the test volume were: `-leading.txt`, `a b.txt`, `back\slash.txt` (one backslash), `café.txt`, `held.txt`, `it's "quoted".txt`, a name with a real tab, a name with a real newline, `नमस्ते.txt` and `😀 party.txt`.
