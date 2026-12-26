# Fixtures

Real output from macOS 27.2.1, lsof 4.91. Only the user name, private paths and the test volume's name were replaced (the volume was renamed with the project, at the same length). `.bin` files contain NUL bytes, so don't open and save them in a text editor.

| File | Command (`lsof -n -P -w` plus) | Exit |
|---|---|---|
| `volume-utf8.bin` | `-F0pcLfan -- /Volumes/WHOLDITTEST`, `LC_ALL=en_US.UTF-8` | 0 |
| `volume-c-locale.bin` | The same with an empty environment | 0 |
| `folder-deep-exit1.bin` | `-F0pcLfan +D /Volumes/WHOLDITTEST` | **1**, with empty stderr |
| `folder-cwd.bin` | `-F0pcLfan +D /Volumes/WHOLDITTEST/Projects` | 0 |
| `missing-path.stderr.txt` | stderr for a path that doesn't exist; stdout was empty | 1 |
| `port-ipv4-ipv6.bin` | `-F0pcLfn -iTCP:<port> -sTCP:LISTEN` | 0 |
| `port-ipv4-ipv6-with-type.bin` | The same with the `t` field | 0 |
| `cwd-one-process.bin` | `-a -p <pid> -d cwd -F0n` | 0 |
| `netstat-listeners.txt` | `netstat -anv -p tcp`, filtered to a few listeners | 0 |
| `power-claims.plist` | Not lsof: the answer of `IOPMCopyAssertionsByProcess`, with a `caffeinate -di` and an `afplay` running. A device address was replaced | |
| `pmset.txt` | Not lsof: `pmset -g` | 0 |

The names on the test volume were: `-leading.txt`, `a b.txt`, `back\slash.txt` (one backslash), `café.txt`, `held.txt`, `it's "quoted".txt`, a name with a real tab, a name with a real newline, `नमस्ते.txt` and `😀 party.txt`.
