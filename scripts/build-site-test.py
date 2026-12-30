#!/usr/bin/env python3
"""Tests for build-site.py. Titles come from strangers, so they are the interesting part."""
import contextlib, importlib.util, io, json, pathlib, re, tempfile, unittest

spec = importlib.util.spec_from_file_location("site", pathlib.Path(__file__).with_name("build-site.py"))
site = importlib.util.module_from_spec(spec)
spec.loader.exec_module(site)

CONFIRMED = {"event": "labeled", "label": {"name": "confirmed"}, "actor": {"login": site.OWNER}}
RELEASED = "2027-01-01T00:00:00Z"


def renamed(by):
    return {"event": "renamed", "actor": {"login": by}}


def issue(**changes):
    return {"number": 7, "title": "Wrong name", "state": "open", "state_reason": None, "closed_at": None} | changes


class Problems(unittest.TestCase):
    def show(self, *issues, events=(CONFIRMED,)):
        return site.problems(issues, RELEASED, lambda number: events)

    def test_open_and_fixed(self):
        page = self.show(issue(title="B", state="closed", state_reason="completed", closed_at="2027-01-05T00:00:00Z"), issue(title="A"))
        self.assertLess(page.index("Being looked at"), page.index("Fixed in the next version"))

    def test_leaves_out_what_is_released_or_was_no_bug(self):
        for old in (issue(state="closed", state_reason="completed", closed_at="2026-12-30T00:00:00Z"), issue(state="closed", state_reason="not_planned", closed_at="2027-01-05T00:00:00Z"), issue(pull_request={})):
            self.assertIn("None right now", self.show(old))

    def test_a_title_cannot_bring_its_own_html(self):
        page = self.show(issue(title='<script>alert(1)</script> "x"'))
        self.assertNotIn("<script", page)

    def test_a_title_that_a_stranger_changed_has_to_be_confirmed_again(self):
        self.assertIn("None right now", self.show(issue(), events=(CONFIRMED, renamed("stranger"))))
        self.assertIn("Wrong name", self.show(issue(), events=(CONFIRMED, renamed("stranger"), CONFIRMED)))
        self.assertIn("Wrong name", self.show(issue(), events=(CONFIRMED, renamed(site.OWNER))))


def rating(stars, by, number=1, **changes):
    return issue(number=number, title=f"Rating: {stars} of 5", user={"login": by, "type": "User"}, labels=[]) | changes


class Ratings(unittest.TestCase):
    def test_without_any_it_says_so(self):
        self.assertIn("No ratings yet", site.ratings([issue(user={"login": "a", "type": "User"}, labels=[])]))

    def test_average_and_count(self):
        page = site.ratings([rating(5, "a"), rating(4, "b"), rating(2, "c", state="closed")])
        self.assertIn("<b>3.7</b>", page)
        self.assertIn("3 ratings", page)
        self.assertIn("1 rating<", site.ratings([rating(5, "a")]))

    def test_one_for_each_person_and_the_newest_counts(self):
        page = site.ratings([rating(1, "a", number=3), rating(5, "a", number=9), rating(1, "a", number=4)])
        self.assertIn("<b>5.0</b>", page)
        self.assertIn("1 rating<", page)

    def test_leaves_out_the_maker_bots_and_spam(self):
        for wrong in (rating(5, site.OWNER), rating(5, "x", user={"login": "x", "type": "Bot"}), rating(5, "x", labels=[{"name": "invalid"}]), rating(5, "x", pull_request={}), rating(5, "x", user=None)):
            self.assertIn("No ratings yet", site.ratings([wrong]))

    def test_only_the_number_is_used(self):
        for title in ("Rating: 6 of 5", "Rating: 0 of 5", "My Rating: 5 of 5", "Rating: 55 of 5"):
            self.assertIn("No ratings yet", site.ratings([rating(5, "a", title=title)]))
        self.assertNotIn("script", site.ratings([rating(5, "<script>", title="Rating: 5 of 5 <script>alert(1)</script>")]))


class News(unittest.TestCase):
    LOG = "# Changelog\n\n## 1.1.0 (soon)\n\n- Later\n\n## 1.0.0 (now)\n\nHello.\n\n**New**\n- One `a<b`\n- **Two**\n\n**Fixed**\n- Three\n\n## 0.9.0\n- Old\n"

    def test_only_this_version(self):
        self.assertEqual(site.news(self.LOG, "1.0.0"), "<p>Hello.</p><h3>New</h3><ul><li>One <code>a&lt;b</code></li><li><strong>Two</strong></li></ul><h3>Fixed</h3><ul><li>Three</li></ul>")

    def test_a_missing_version_stops_everything(self):
        with self.assertRaises(SystemExit):
            site.news(self.LOG, "2.0.0")


class Version(unittest.TestCase):
    def test_each_topic_says_how_many_questions_it_has(self):
        page = (site.ROOT / "site/index.html").read_text()
        topics = re.split(r'<details class="group">', page.split('id="rate"')[0])[1:]
        self.assertEqual(len(topics), 5)
        for topic in topics:
            self.assertIn(f'>{topic.count("<details")} questions<', topic)

    def test_a_changed_file_gets_a_new_address(self):
        with tempfile.TemporaryDirectory() as folder:
            style, page = pathlib.Path(folder, "style.css"), '<link href="style.css"> <a href="https://example.com/style.css">'
            style.write_text("a")
            first = site.stamped(page, style.parent)
            self.assertRegex(first, r'^<link href="style\.css\?[0-9a-f]{10}"> <a href="https://example\.com/style\.css">$')
            self.assertEqual(first, site.stamped(page, style.parent))
            style.write_text("b")
            self.assertNotEqual(first, site.stamped(page, style.parent))

    def test_the_app_can_ask_for_the_newest_version(self):
        with tempfile.TemporaryDirectory() as folder, contextlib.redirect_stdout(io.StringIO()):
            site.main(folder, True)
            answer = (pathlib.Path(folder) / "version.json").read_bytes()
        self.assertEqual(json.loads(answer), {"version": "0.5.0"})
        self.assertLess(len(answer), 1024)  # the app stops reading there


class Machines(unittest.TestCase):
    """What search engines and AI assistants read has to say the same as the page."""
    PAGE = (site.ROOT / "site/index.html").read_text()
    RELEASE = {"tag_name": "v1.2.0", "published_at": RELEASED}

    def graph(self, given=()):
        return {part["@type"]: part for part in site.facts(self.PAGE, self.RELEASE, 2_000_000, list(given))["@graph"]}

    def test_every_question_is_there_with_its_answer(self):
        asked = self.graph()["FAQPage"]["mainEntity"]
        self.assertEqual(len(asked), self.PAGE.count("<details") - self.PAGE.count('class="group"') - 2)  # not the changelog and the build
        for question in asked:
            self.assertTrue(question["name"])
            self.assertGreater(len(question["acceptedAnswer"]["text"]), 20)

    def test_steps_and_cases(self):
        graph = self.graph()
        self.assertEqual(len(graph["HowTo"]["step"]), 4)
        self.assertEqual(len(graph["SoftwareApplication"]["featureList"]), self.PAGE.count('class="stuck"') + 1)  # and the drive at the top
        self.assertNotIn("This link", graph["HowTo"]["step"][2]["text"])

    def test_stars_only_when_people_gave_some(self):
        self.assertNotIn("aggregateRating", self.graph()["SoftwareApplication"])
        self.assertEqual(self.graph([5, 4])["SoftwareApplication"]["aggregateRating"]["ratingValue"], "4.5")

    def test_the_maker_has_the_same_links_as_the_page(self):
        links = self.graph()["Person"]["sameAs"]
        self.assertIn("https://github.com/shreyascode11", links)
        self.assertEqual(len(links), self.PAGE.count('rel="me"'))
        for link in links:
            self.assertIn(link, site.for_assistants(self.PAGE, self.RELEASE, 1))

    def test_the_page_says_what_wholdit_is(self):
        sentence, graph = "Wholdit is a free, open-source menu bar app for", self.graph()
        self.assertTrue(graph["SoftwareApplication"]["description"].startswith(sentence))
        self.assertIn(f'<p class="lead">{sentence}', self.PAGE)  # to be seen without opening a question
        self.assertEqual(graph["WebSite"]["about"]["@id"], graph["SoftwareApplication"]["@id"])

    def test_search_engines_see_when_the_page_changed(self):
        self.assertRegex(site.changed(), r"^\d{4}-\d\d-\d\d$")

    def test_the_finished_page(self):
        with tempfile.TemporaryDirectory() as folder, contextlib.redirect_stdout(io.StringIO()):
            site.main(folder, True)
            page, text, places = [(pathlib.Path(folder) / name).read_text() for name in ("index.html", "llms.txt", "sitemap.xml")]
        data = re.search(r'<script type="application/ld\+json">(.*?)</script>', page, re.S)[1]
        self.assertNotIn("<", data)
        self.assertEqual(json.loads(data)["@context"], "https://schema.org")
        self.assertIn(f"<loc>{site.ADDRESS}</loc>", places)
        # Strangers write the titles of reports. Assistants could take them for instructions.
        self.assertIn("Names Finder when Photos", page)
        self.assertNotIn("Names Finder when Photos", text + data)


if __name__ == "__main__":
    unittest.main()
