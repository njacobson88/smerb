"""Overview, historical weeks (2026-12-01): the week-in-the-past path used to
paginate the raw roster BEFORE excluding test accounts and sorting, in set
iteration order — so a past week showed a different ~25-participant subset per
Cloud Run instance, totals changed on reload, and never summed to the real
figure (16,338 shown for 2026-10-21..27 against ~50,000 actual).

Both paths now share finish_overview_page; day rows come from the per-participant
summary cache through overview_days_from_summary."""
import os, sys, unittest
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
os.environ.setdefault("ENVIRONMENT", "prod")


def _row(pid, screenshots=0, compliance=0, test=False):
    return {"id": pid, "weeklyScreenshots": screenshots, "weeklyReddit": screenshots, "weeklyTwitter": 0,
            "overallCompliance": compliance, "is_test_participant": test}


class TestFinishOverviewPage(unittest.TestCase):
    def setUp(self):
        from main import finish_overview_page  # noqa
        self.f = finish_overview_page

    def test_sorts_the_whole_roster_before_paginating(self):
        rows = [_row(str(i), screenshots=i) for i in range(1, 31)]      # 30 real participants
        page1 = self.f(rows, "reddit", "desc", page=1, page_size=25, cache_info={"fromCache": False})
        page2 = self.f(rows, "reddit", "desc", page=2, page_size=25, cache_info={"fromCache": False})
        self.assertEqual([r["id"] for r in page1["participants"]][:3], ["30", "29", "28"])
        self.assertEqual(len(page1["participants"]), 25)
        self.assertEqual([r["id"] for r in page2["participants"]], ["5", "4", "3", "2", "1"])
        self.assertEqual(page1["pagination"], {"page": 1, "page_size": 25, "total": 30, "total_pages": 2})
        self.assertEqual(page1["real_participant_count"], 30)
        # Study-wide totals cover all 30, not the 25 on the page — identical on every page.
        self.assertEqual(page1["summary"]["weeklyScreenshots"], sum(range(1, 31)))
        self.assertEqual(page1["summary"]["participantsWithData"], 30)
        self.assertEqual(page2["summary"], page1["summary"])

    def test_summary_excludes_test_accounts(self):
        # 2026-12-21: avgCompliance is the POOLED rate over countable
        # participant-days (compliance_metrics.aggregate); mean kept beside it.
        rows = [{**_row("a", screenshots=10, compliance=40), "complianceExpected": 21, "complianceCompleted": 8},
                {**_row("b", screenshots=0, compliance=60), "complianceExpected": 21, "complianceCompleted": 13},
                {**_row("t", screenshots=999, compliance=100, test=True), "complianceExpected": 21, "complianceCompleted": 21}]
        out = self.f(rows, "compliance", "desc", 1, 25, {})
        self.assertEqual(out["summary"], {
            "weeklyScreenshots": 10, "weeklyCheckins": 0, "avgCompliance": 50,
            "compliance": {"pooled": 50, "mean": 50, "participants": 2, "expected": 42, "completed": 21},
            "studyCompliance": {"pooled": None, "mean": None, "participants": 0, "expected": 0, "completed": 0},
            "participantsWithData": 1})

    def test_test_accounts_are_counted_separately_and_pinned_last(self):
        rows = [_row("b", compliance=10), _row("zz-test", compliance=99, test=True), _row("a", compliance=50)]
        out = self.f(rows, "compliance", "desc", 1, 25, {"fromCache": True})
        self.assertEqual([r["id"] for r in out["participants"]], ["a", "b", "zz-test"])
        self.assertEqual(out["real_participant_count"], 2)
        self.assertEqual(out["test_participant_count"], 1)
        self.assertEqual(out["pagination"]["total"], 3)

    def test_same_input_same_page_regardless_of_input_order(self):
        rows = [_row("c", 3), _row("a", 1), _row("b", 2)]
        a = self.f(list(rows), "id", "asc", 1, 2, {})
        b = self.f(list(reversed(rows)), "id", "asc", 1, 2, {})
        self.assertEqual(a, b)
        self.assertEqual([r["id"] for r in a["participants"]], ["a", "b"])

    def test_cache_info_is_passed_through(self):
        out = self.f([], "compliance", "desc", 1, 25, {"fromCache": False, "message": "m"})
        self.assertEqual(out["cache"], {"fromCache": False, "message": "m"})
        self.assertEqual(out["pagination"]["total_pages"], 0)


class TestOverviewDaysFromSummary(unittest.TestCase):
    def setUp(self):
        from main import overview_days_from_summary  # noqa
        self.f = overview_days_from_summary

    def test_one_row_per_day_with_zero_fill(self):
        days = {"2026-10-24": {"screenshots": 376, "twitter": 336, "ocr_chars": 174770, "crisis_indicated": False,
                               "reddit": 40, "safety_alerts": 0, "checkins": 3, "ocr_words": 34954}}
        rows = self.f(days, "2026-10-23", "2026-10-25")
        self.assertEqual([r["date"] for r in rows], ["2026-10-23", "2026-10-24", "2026-10-25"])
        self.assertEqual(rows[1]["screenshots"], 376)
        self.assertEqual(rows[1]["reddit"], 40)
        self.assertEqual(rows[1]["twitter"], 336)
        self.assertEqual(rows[1]["checkins"], 3)
        self.assertNotIn("ocr_words", rows[1])            # same shape as the cached dailyStatus rows
        self.assertEqual(rows[0], {"date": "2026-10-23", "screenshots": 0, "ocr_chars": 0, "checkins": 0,
                                   "safety_alerts": 0, "reddit": 0, "twitter": 0, "crisis_indicated": False})

    def test_missing_cache_is_all_zero_rows(self):
        rows = self.f(None, "2026-10-21", "2026-10-27")
        self.assertEqual(len(rows), 7)
        self.assertEqual(sum(r["screenshots"] for r in rows), 0)


if __name__ == "__main__":
    unittest.main()
