#!/usr/bin/env python3
"""Makes the website: copies site/ and fills in what changes by itself.

    scripts/build-site.py <folder>            asks GitHub for the newest release and the known problems
    scripts/build-site.py <folder> --sample   uses made-up ones, to see how the page looks
    scripts/build-site.py <folder> --sample --unrated   the same, before anyone has rated it

It fills the places between <!--name--> and <!--/name--> in site/index.html:
version, size, date, news, problems, ratings. It also writes version.json, which tells the app
what the newest version is. .github/workflows/website.yml runs it.
"""
import hashlib, html, json, os, pathlib, re, shutil, sys, urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
REPO = "shreyascode11/Wholdit"
OWNER = REPO.split("/")[0]
LABEL = "confirmed"  # only people who may write to the repo can set a label
SPAM = "invalid"  # a rating with this label doesn't count


def github(path):
    request = urllib.request.Request(f"https://api.github.com/repos/{REPO}/{path}", headers={"Accept": "application/vnd.github+json"})
    if token := os.environ.get("GITHUB_TOKEN"):
        request.add_header("Authorization", f"Bearer {token}")
    with urllib.request.urlopen(request, timeout=30) as answer:
        return json.load(answer)


def inline(text):
    """One line of Markdown, as far as the changelog uses it."""
    text = html.escape(text)
    text = re.sub(r"`([^`]+)`", r"<code>\1</code>", text)
    text = re.sub(r"\*\*([^*]+)\*\*", r"<strong>\1</strong>", text)
    return re.sub(r"\[([^\]]+)\]\((https://[^)\s]+)\)", r'<a href="\2">\1</a>', text)


def news(changelog, version):
    """What the changelog says about one version, as HTML."""
    found = re.search(rf"^## {re.escape(version)}\b.*?\n(.*?)(?=^## |\Z)", changelog, re.M | re.S)
    if not found:
        raise SystemExit(f"CHANGELOG.md says nothing about {version}")
    out, is_list = [], False
    for line in found[1].splitlines():
        if line.startswith("- "):
            out.append(("" if is_list else "<ul>") + f"<li>{inline(line[2:])}</li>")
            is_list = True
        elif line.strip():
            out.append(("</ul>" if is_list else "") + (f"<h3>{html.escape(line.strip('*'))}</h3>" if line.startswith("**") else f"<p>{inline(line)}</p>"))
            is_list = False
    return "".join(out) + ("</ul>" if is_list else "")


def is_trusted(events):
    """Whoever wrote a report can change its title later. Then it has to be confirmed again."""
    good = False
    for event in events:
        if event["event"] == "labeled" and event["label"]["name"] == LABEL:
            good = True
        elif event["event"] == "renamed" and (event["actor"] or {}).get("login") != OWNER:
            good = False
    return good


def problems(issues, released, events):
    """Open ones first, then those that are fixed but not in a release yet."""
    rows = []
    for issue in issues:
        is_open = issue["state"] == "open"
        is_fixed = issue.get("state_reason") == "completed" and issue["closed_at"] and issue["closed_at"] > released
        if "pull_request" in issue or not (is_open or is_fixed) or not is_trusted(events(issue["number"])):
            continue
        link = f'<a href="https://github.com/{REPO}/issues/{int(issue["number"])}">{html.escape(issue["title"])}</a>'
        rows.append((is_fixed, f'<li class="{"fixed" if is_fixed else "open"}">{link}<span>{"Fixed in the next version" if is_fixed else "Being looked at"}</span></li>'))
    rows.sort(key=lambda row: row[0])
    return f'<ul class="problems">{"".join(row for _, row in rows)}</ul>' if rows else '<p class="none">None right now.</p>'


def ratings(issues):
    """Everyone's stars. Only the number is taken from the title, so nothing that strangers write gets on the page."""
    newest = {}
    for issue in sorted(issues, key=lambda issue: issue["number"]):
        stars, by = re.match(r"Rating: ([1-5]) of 5(?!\w)", issue["title"]), issue["user"] or {}
        if stars and "pull_request" not in issue and by.get("type") == "User" and by["login"] != OWNER and SPAM not in [label["name"] for label in issue["labels"]]:
            newest[by["login"]] = int(stars[1])
    if not newest:
        return '<p class="none">No ratings yet. Yours would be the first.</p>'
    given, bars = list(newest.values()), []
    for stars in range(5, 0, -1):
        count = given.count(stars)
        bars.append(f'<li><span>{stars} star{"s" * (stars > 1)}</span><svg aria-hidden="true"><rect width="100%" height="100%" rx="6"/><rect class="part" width="{100 * count / len(given):.0f}%" height="100%" rx="6"/></svg><span>{count}</span></li>')
    return f'<p class="average"><b>{sum(given) / len(given):.1f}</b> out of 5</p><p class="from">From {len(given)} rating{"s" * (len(given) > 1)}</p><ul class="bars">{"".join(bars)}</ul>'


def every_issue():
    found = []
    for number in range(1, 21):
        page = github(f"issues?state=all&per_page=100&page={number}")
        found += page
        if len(page) < 100:
            break
    return found


def fill(page, name, content):
    page, count = re.subn(rf"(<!--{name}-->).*?(<!--/{name}-->)", lambda m: m[1] + content + m[2], page, flags=re.S)
    if not count:
        raise SystemExit(f"site/index.html has no place for {name}")
    return page


def stamped(page, folder):
    """Browsers keep every file for ten minutes. With its content in the address, a changed file is always asked for again."""
    def stamp(m):
        return f"{m[1]}?{hashlib.sha256((folder / m[1]).read_bytes()).hexdigest()[:10]}"
    return re.sub(r'(?<=")((?:style\.css|script\.js|images/[\w.-]+))(?=")', stamp, page)


def main(folder, is_sample):
    if is_sample:
        release = {"tag_name": "v0.5.0", "published_at": "2026-12-26T18:50:00Z", "assets": [{"name": "Wholdit.zip", "size": 2646531}]}
        issues = [{"number": 1, "title": "Names Finder when Photos is holding the drive", "state": "open"},
                  {"number": 2, "title": "A <b>very</b> long title about a port that was free again but was still listed", "state": "closed", "state_reason": "completed", "closed_at": "2027-01-02T10:00:00Z"}]
        events = lambda number: [{"event": "labeled", "label": {"name": LABEL}}]
        rated = [{"number": n, "title": f"Rating: {stars} of 5", "user": {"login": f"sample-{n}", "type": "User"}, "labels": []} for n, stars in enumerate([5, 5, 4, 5, 2])]
        if "--unrated" in sys.argv:
            rated = []
    else:
        release = github("releases/latest")
        issues = github(f"issues?labels={LABEL}&state=all&per_page=50")
        events = lambda number: github(f"issues/{number}/events?per_page=100")
        rated = every_issue()
    version = release["tag_name"].removeprefix("v")
    if not re.fullmatch(r"[0-9]{1,4}(\.[0-9]{1,4}){1,2}", version):  # the same rule as AppVersion in the app
        raise SystemExit(f"{version} is no version that the app understands")
    size = next(a["size"] for a in release["assets"] if a["name"] == "Wholdit.zip")
    page, changelog = (ROOT / "site/index.html").read_text(), (ROOT / "CHANGELOG.md").read_text()
    date = re.search(rf"^## {re.escape(version)} \((\d.*?)\)", changelog, re.M)
    page = fill(page, "version", html.escape(version))
    page = fill(page, "size", f"{size / 1e6:.1f} MB")
    page = fill(page, "date", f", from {html.escape(date[1])}" if date else "")
    page = fill(page, "ratings", ratings(rated))
    page = fill(page, "news", news(changelog, version))
    known = problems(issues, release["published_at"], events)
    page = fill(page, "problems", known)
    folder = pathlib.Path(folder)
    shutil.copytree(ROOT / "site", folder, dirs_exist_ok=True)
    (folder / "index.html").write_text(stamped(page, folder))
    (folder / "version.json").write_text(json.dumps({"version": version}) + "\n")
    print(f"✓ {folder}: version {version}, {known.count('<li')} known problems")


if __name__ == "__main__":
    if len(sys.argv) < 2 or sys.argv[1].startswith("-"):
        raise SystemExit(__doc__)
    main(sys.argv[1], "--sample" in sys.argv)
