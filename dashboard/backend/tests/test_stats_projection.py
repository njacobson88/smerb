"""compute_participant_stats streams events with a field projection (select).
Every field the aggregation loop reads must be in that projection; a field
that is read but not selected is silently None for every event.

2026-12-03: screenshotUrl / screenshotStoragePath were read for the
"screenshots not uploading" badge but never selected, so the badge showed on
every active participant (25 of 31) while images were in fact arriving."""
import inspect, os, re, sys, unittest
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
os.environ.setdefault("ENVIRONMENT", "prod")


class TestEventProjectionCoversEveryFieldRead(unittest.TestCase):
    def setUp(self):
        import main  # noqa
        self.src = inspect.getsource(main.compute_participant_stats)

    def selected_fields(self):
        m = re.search(r"\.select\(\[(.*?)\]\)", self.src, re.S)
        self.assertIsNotNone(m, "events query has no select() projection")
        return set(re.findall(r'"([^"]+)"', m.group(1)))

    def test_top_level_fields_read_by_the_loop_are_selected(self):
        selected = self.selected_fields()
        read = set(re.findall(r'event\.get\(\s*"([A-Za-z_]+)"', self.src))
        read -= {"ocr", "html", "data"}          # map parents: their sub-fields are checked below
        missing = read - selected
        self.assertFalse(missing, f"read but not selected: {sorted(missing)}")

    def test_nested_fields_read_by_the_loop_are_selected(self):
        selected = self.selected_fields()
        for parent, var in (("data", "data"), ("html", "html"), ("ocr", "ocr")):
            keys = set(re.findall(rf'\b{var}\.get\(\s*"([A-Za-z_]+)"', self.src))
            missing = {f"{parent}.{k}" for k in keys} - selected
            self.assertFalse(missing, f"read but not selected: {sorted(missing)}")

    def test_screenshot_image_fields_are_selected(self):
        selected = self.selected_fields()
        for f in ("screenshotUrl", "screenshotStoragePath", "data.pendingEvents", "data.stuckEvents", "data.signedIn"):
            self.assertIn(f, selected)


if __name__ == "__main__":
    unittest.main()
