"""Overview check-in compliance: countable days, per-day cap, pre-start = None,
pooled vs mean aggregation (PI-specified 2026-12-21)."""
import os
import sys
import unittest
from datetime import date

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import compliance_metrics as cm  # noqa: E402

TODAY = date(2026, 12, 21)


def days(spec):
    return [{"date": d, "checkins": n} for d, n in spec.items()]


class ExpectedDays(unittest.TestCase):
    def test_quiet_days_inside_the_window_count(self):
        # Started Dec 1; window Dec 15-21 -> 7 countable days whatever the activity.
        self.assertEqual(cm.expected_days("2026-12-01", "2026-12-15", "2026-12-21", TODAY), 7)

    def test_window_clipped_to_study_start_and_today(self):
        self.assertEqual(cm.expected_days("2026-12-18", "2026-12-15", "2026-12-21", TODAY), 4)  # 18,19,20,21
        self.assertEqual(cm.expected_days("2026-12-18", "2026-12-15", "2026-12-28", TODAY), 4)  # future days don't count

    def test_pre_start_and_unknown_start_expect_nothing(self):
        self.assertEqual(cm.expected_days("2026-12-25", "2026-12-15", "2026-12-21", TODAY), 0)
        self.assertEqual(cm.expected_days(None, "2026-12-15", "2026-12-21", TODAY), 0)

    def test_window_after_the_90_day_period_expects_nothing(self):
        # Started Sep 1 -> period Sep 1 .. Nov 29 (90 days); December window outside it.
        self.assertEqual(cm.expected_days("2026-09-01", "2026-12-15", "2026-12-21", TODAY), 0)
        self.assertEqual(cm.expected_days("2026-09-01", "2026-11-25", "2026-12-05", TODAY), 5)  # 25..29


class Completed(unittest.TestCase):
    def test_cap_per_day_and_only_countable_days(self):
        d = days({"2026-12-14": 3, "2026-12-15": 5, "2026-12-16": 2, "2026-12-22": 3})
        # Dec 14 is outside the window, Dec 22 is in the future; Dec 15 capped at 3.
        self.assertEqual(cm.completed_checkins(d, "2026-12-01", "2026-12-15", "2026-12-21", TODAY, 3), 5)

    def test_checkins_before_study_start_do_not_count(self):
        d = days({"2026-12-10": 3, "2026-12-18": 1})
        self.assertEqual(cm.completed_checkins(d, "2026-12-18", "2026-12-08", "2026-12-21", TODAY, 3), 1)


class Fields(unittest.TestCase):
    def test_two_active_days_out_of_seven_is_not_100_percent(self):
        d = days({"2026-12-15": 3, "2026-12-16": 3})
        f = cm.compliance_fields(d, "2026-12-01", "2026-12-15", "2026-12-21", TODAY, 3)
        self.assertEqual((f["complianceCompleted"], f["complianceExpected"]), (6, 21))
        self.assertEqual(f["overallCompliance"], 29)

    def test_pre_start_participant_has_no_compliance_not_zero(self):
        f = cm.compliance_fields([], "2026-12-25", "2026-12-15", "2026-12-21", TODAY, 3, all_days={})
        self.assertIsNone(f["overallCompliance"])
        self.assertIsNone(f["studyCompliance"])
        self.assertEqual(f["studyExpected"], 0)

    def test_since_start_uses_every_day_from_the_start_date(self):
        all_days = {"2026-12-11": {"checkins": 3}, "2026-12-12": {"checkins": 2}, "2026-12-20": {"checkins": 1}}
        window = [{"date": d, **v} for d, v in all_days.items()]
        f = cm.compliance_fields(window, "2026-12-11", "2026-12-15", "2026-12-21", TODAY, 3, all_days=all_days)
        self.assertEqual(f["studyExpected"], 33)   # Dec 11..21 = 11 days x 3
        self.assertEqual(f["studyCompleted"], 6)
        self.assertEqual(f["studyCompliance"], 18)
        self.assertEqual(f["overallCompliance"], 5)  # window: 1 of 21


class Aggregate(unittest.TestCase):
    def test_pooled_vs_mean_and_exclusions(self):
        rows = [
            {"complianceExpected": 21, "complianceCompleted": 21, "overallCompliance": 100},  # heavy, perfect
            {"complianceExpected": 21, "complianceCompleted": 0, "overallCompliance": 0},
            {"complianceExpected": 3, "complianceCompleted": 3, "overallCompliance": 100},    # started yesterday
            {"complianceExpected": 0, "complianceCompleted": 0, "overallCompliance": None},   # pre-start: excluded
        ]
        a = cm.aggregate(rows)
        self.assertEqual(a["participants"], 3)
        self.assertEqual(a["pooled"], 53)   # 24 / 45
        self.assertEqual(a["mean"], 67)     # (100 + 0 + 100) / 3
        self.assertEqual((a["expected"], a["completed"]), (45, 24))

    def test_nobody_in_period(self):
        a = cm.aggregate([{"complianceExpected": 0}])
        self.assertIsNone(a["pooled"])
        self.assertIsNone(a["mean"])


if __name__ == "__main__":
    unittest.main()
