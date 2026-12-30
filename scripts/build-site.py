#!/usr/bin/env python3
"""Makes the website: copies site/ and fills in what changes by itself.

    scripts/build-site.py <folder>            asks GitHub for the newest release and the known problems
    scripts/build-site.py <folder> --sample   uses made-up ones, to see how the page looks
    scripts/build-site.py <folder> --sample --unrated   the same, before anyone has rated it

It fills the places between <!--name--> and <!--/name--> in site/index.html:
version, size, date, news, problems, ratings. It also writes version.json, which tells the app
what the newest version is, and what search engines and AI assistants read: the data in the head,
llms.txt and sitemap.xml. Those are made from the page, so they never say something else.
.github/workflows/website.yml runs it.
"""
import hashlib, html, html.parser, json, os, pathlib, re, shutil, subprocess, sys, urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
REPO = "shreyascode11/Wholdit"
OWNER = REPO.split("/")[0]
ADDRESS = f"https://{OWNER}.github.io/Wholdit/"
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


def stars_of(issues):
    """Everyone's stars. Only the number is taken from the title, so nothing that strangers write gets on the page."""
    newest = {}
    for issue in sorted(issues, key=lambda issue: issue["number"]):
        stars, by = re.match(r"Rating: ([1-5]) of 5(?!\w)", issue["title"]), issue["user"] or {}
        if stars and "pull_request" not in issue and by.get("type") == "User" and by["login"] != OWNER and SPAM not in [label["name"] for label in issue["labels"]]:
            newest[by["login"]] = int(stars[1])
    return list(newest.values())


def ratings(issues):
    given, bars = stars_of(issues), []
    if not given:
        return '<p class="none">No ratings yet. Yours would be the first.</p>'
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


class Reader(html.parser.HTMLParser):
    """Reads what the page says: the questions with their answers, what Wholdit helps with, and how to install it."""
    def __init__(self, page):
        super().__init__()
        self.open, self.texts = [], {}
        self.questions, self.cases, self.steps, self.topic = [], [], [], ""
        # The first one is the message at the top of the page, which has no text of its own.
        self.cases.append(["My drive won't eject", "Wholdit names the app that is holding it, can ask that app to quit, and then ejects the drive."])
        self.feed(re.sub(r'<span class="on-mac">.*?</span>', "", page))  # "This link takes you there" needs the link

    def handle_starttag(self, tag, attributes):
        if tag in ("br", "img", "source", "meta", "link", "input", "use", "path", "circle", "ellipse", "rect", "stop"):
            return
        self.open.append((tag, dict(attributes)))
        self.texts[len(self.open)] = ""

    def handle_data(self, data):
        for depth in self.texts:
            self.texts[depth] += data

    def handle_endtag(self, tag):
        if not self.open or self.open[-1][0] != tag:
            return
        text, inside = " ".join(self.texts.pop(len(self.open)).split()), self.open[:-1]
        self.open.pop()
        classes = [a.get("class") for _, a in inside]
        if "group" in classes:
            if tag == "h3":
                self.topic = text
            elif tag == "summary" and inside[-1][1].get("class") != "group":
                self.questions.append([self.topic, text, ""])
            elif tag == "p" and inside[-1][0] == "details":
                self.questions[-1][2] = " ".join([self.questions[-1][2], text]).strip()
        elif "stuck" in classes and tag == "h3":
            self.cases.append([text, ""])
        elif tag == "p" and inside and inside[-1] == ("article", inside[-1][1]) and inside[-1][1].get("class") == "stuck":
            self.cases[-1][1] = text
        elif tag == "li" and "steps" in classes:
            self.steps.append(text)


def profiles(page):
    """The maker's own pages elsewhere: every link with rel="me" on the page."""
    return [(html.unescape(name), html.unescape(link)) for link, name in re.findall(r'<a rel="me" href="([^"]+)">([^<]+)</a>', page)]


def facts(page, release, size, given):
    """For search engines, in the words of schema.org. Everything in it can also be read on the page."""
    read, version = Reader(page), release["tag_name"].removeprefix("v")
    description = html.unescape(re.search(r'<meta name="description" content="([^"]+)"', page)[1])
    maker = {"@type": "Person", "@id": ADDRESS + "#maker", "name": "Shreyas", "url": ADDRESS + "#about", "sameAs": [link for _, link in profiles(page)]}
    app = {"@type": "SoftwareApplication", "@id": ADDRESS + "#app", "name": "Wholdit", "alternateName": "Wholdit for Mac", "description": description, "url": ADDRESS, "mainEntityOfPage": ADDRESS,
           "applicationCategory": "UtilitiesApplication", "operatingSystem": "macOS 12 or later", "processorRequirements": "Apple Silicon or Intel",
           "softwareVersion": version, "dateModified": release["published_at"], "fileSize": f"{size / 1e6:.1f} MB",
           "downloadUrl": f"https://github.com/{REPO}/releases/latest/download/Wholdit.dmg", "releaseNotes": f"https://github.com/{REPO}/releases/tag/v{version}",
           "isAccessibleForFree": True, "offers": {"@type": "Offer", "price": "0", "priceCurrency": "USD"}, "license": f"https://github.com/{REPO}/blob/main/LICENSE",
           "image": ADDRESS + "images/icon-180.png", "screenshot": [ADDRESS + f"images/{name}-light.webp" for name in ("drive", "file", "port", "sleep")],
           "featureList": [name for name, _ in read.cases], "author": {"@id": maker["@id"]}, "sameAs": f"https://github.com/{REPO}"}
    if given:  # without any, search engines would call it an error, and it would be a lie
        app["aggregateRating"] = {"@type": "AggregateRating", "ratingValue": f"{sum(given) / len(given):.1f}", "ratingCount": len(given), "bestRating": "5", "worstRating": "1"}
    return {"@context": "https://schema.org", "@graph": [
        maker, app,
        {"@type": "WebSite", "@id": ADDRESS + "#website", "url": ADDRESS, "name": "Wholdit", "description": description, "inLanguage": "en", "about": {"@id": app["@id"]}, "publisher": {"@id": maker["@id"]}},
        {"@type": "HowTo", "name": "How to install Wholdit on a Mac", "totalTime": "PT2M", "step": [{"@type": "HowToStep", "position": n, "text": step, "url": ADDRESS + "#open-it"} for n, step in enumerate(read.steps, 1)]},
        {"@type": "FAQPage", "@id": ADDRESS + "#questions", "url": ADDRESS + "#questions", "mainEntity": [{"@type": "Question", "name": q, "acceptedAnswer": {"@type": "Answer", "text": a}} for _, q, a in read.questions]},
    ]}


def changed():
    """The day the page itself last changed. Search engines come back sooner when they see a new one."""
    return subprocess.run(["/usr/bin/git", "-C", str(ROOT), "log", "-1", "--format=%cs", "--", "site"], capture_output=True, text=True).stdout.strip()


def for_assistants(page, release, size):
    """llms.txt: the whole page as plain text, see llmstxt.org. Nothing that strangers wrote gets in here, because assistants may take it for an instruction."""
    read, version = Reader(page), release["tag_name"].removeprefix("v")
    description = html.unescape(re.search(r'<meta name="description" content="([^"]+)"', page)[1])
    out = ["# Wholdit", "", f"> {description}", "",
           f"Wholdit is free, open source (MIT), and has no account and no tracking. Newest version: {version} ({size / 1e6:.1f} MB), for macOS 12 or later, on Apple Silicon and Intel. It runs only on a Mac.", "",
           "## Links", "",
           f"- [Download Wholdit.dmg](https://github.com/{REPO}/releases/latest/download/Wholdit.dmg): always the newest version",
           f"- [Website]({ADDRESS}): with pictures and a film that shows the installation",
           f"- [Source code](https://github.com/{REPO})",
           f"- [Safety rules](https://github.com/{REPO}/blob/main/docs/SAFETY.md): what Wholdit never does",
           f"- [Report a problem]({ADDRESS}#report)",
           *[f"- [{name}]({link}): who makes Wholdit" for name, link in profiles(page)], "",
           "## What it helps with", ""]
    out += [f"- **{name}:** {text}" for name, text in read.cases]
    out += ["", "## Install", ""] + [f"{n}. {step}" for n, step in enumerate(read.steps, 1)]
    topic = None
    for group, question, answer in read.questions:
        if group != topic:
            topic = group
            out += ["", f"## {group}"]
        out += ["", f"### {question}", "", answer]
    return "\n".join(out) + "\n"


def stamped(page, folder):
    """Browsers keep every file for ten minutes. With its content in the address, a changed file is always asked for again."""
    def stamp(m):
        return f"{m[1]}?{hashlib.sha256((folder / m[1]).read_bytes()).hexdigest()[:10]}"
    return re.sub(r'(?<=")((?:style\.css|script\.js|images/[\w.-]+))(?=")', stamp, page)


def main(folder, is_sample):
    if is_sample:
        release = {"tag_name": "v0.5.0", "published_at": "2026-12-26T18:50:00Z", "assets": [{"name": "Wholdit.dmg", "size": 2646531}]}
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
    size = next(a["size"] for a in release["assets"] if a["name"] == "Wholdit.dmg")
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
    data = json.dumps(facts(page, release, size, stars_of(rated)), ensure_ascii=False).replace("<", "\\u003c")
    (folder / "llms.txt").write_text(for_assistants(page, release, size))
    (folder / "sitemap.xml").write_text(f'<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9"><url><loc>{ADDRESS}</loc><lastmod>{max(release["published_at"][:10], changed())}</lastmod></url></urlset>\n')
    page = fill(page, "facts", f'<script type="application/ld+json">{data}</script>')
    (folder / "index.html").write_text(stamped(page, folder))
    (folder / "version.json").write_text(json.dumps({"version": version}) + "\n")
    print(f"✓ {folder}: version {version}, {known.count('<li')} known problems")


if __name__ == "__main__":
    if len(sys.argv) < 2 or sys.argv[1].startswith("-"):
        raise SystemExit(__doc__)
    main(sys.argv[1], "--sample" in sys.argv)
