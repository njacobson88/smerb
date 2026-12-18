"""NIMH RMR numbers: classification rules, cumulative counting, period table,
target schedule integrity and the draft comment. Pure functions only."""
import os
import sys
import unittest
from datetime import date

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import nimh_recruitment as nr  # noqa: E402


def row(rid, event="consent__screener_arm_1", **fields):
    r = {"record_id": rid, "redcap_event_name": event}
    r.update(fields)
    return r


def boxes(field, n, checked):
    return {f"{field}___{i}": ("1" if i in checked else "0") for i in range(1, n + 1)}


def participant(rid, start, interview=None, race=(5,), hisp=(1,), qualified="1", app_id="123456789"):
    """Two REDCap rows per record, like the real export: demographics on the
    consent event, qualification on the interview event."""
    demo = row(rid, **boxes("participant_race", 7, set(race)),
               **boxes("hispanic_latino_spanish", 6, set(hisp)), ic_date=interview or start)
    qual = row(rid, event="interview_arm_1", subj_qualified=qualified, socialscope_app_id=app_id,
               participation_start_date=(start + " 09:00") if start else "",
               nda_interview_date=interview or "")
    return [demo, qual]


class Schedule(unittest.TestCase):
    def test_schedule_is_34_periods_monotone_and_ends_at_final_targets(self):
        self.assertEqual(len(nr.TARGET_SCHEDULE), 34)
        dates = [d for d, *_ in nr.TARGET_SCHEDULE]
        self.assertEqual(dates, sorted(dates))
        # Tri-yearly through 2026-12-01, then monthly Jan 2027 .. Apr 2029.
        self.assertEqual(dates[5], "2026-12-01")
        self.assertEqual(dates[6], "2027-01-01")
        self.assertEqual(dates[-1], "2029-04-01")
        self.assertEqual(nr.TARGET_SCHEDULE[-1][1:], (800, 260, 184))
        self.assertEqual(nr.TARGET_SCHEDULE[6][1:], (58, 19, 13))
        for col in (1, 2, 3):
            vals = [r[col] for r in nr.TARGET_SCHEDULE[6:]]
            self.assertEqual(vals, sorted(vals), f"column {col} not monotone")

    def test_next_period(self):
        self.assertEqual(nr.next_period(date(2026, 12, 18)), "2027-01-01")
        self.assertEqual(nr.next_period(date(2027, 1, 1)), "2027-02-01")
        self.assertIsNone(nr.next_period(date(2029, 4, 1)))


class Classification(unittest.TestCase):
    def test_race(self):
        self.assertEqual(nr.classify_race({5}), "white")
        self.assertEqual(nr.classify_race({2}), "minority")
        self.assertEqual(nr.classify_race({2, 5}), "minority")  # more than one race
        self.assertEqual(nr.classify_race({6}), "minority")     # another race
        self.assertEqual(nr.classify_race({7}), "unknown")      # prefer not to answer
        self.assertEqual(nr.classify_race(set()), "unknown")

    def test_hispanic(self):
        self.assertEqual(nr.classify_hispanic({1}), "not_hispanic")
        for c in (2, 3, 4, 5):
            self.assertEqual(nr.classify_hispanic({c}), "hispanic")
        self.assertEqual(nr.classify_hispanic({6}), "unknown")
        self.assertEqual(nr.classify_hispanic(set()), "unknown")

    def test_only_qualified_with_app_id_count(self):
        rows = (participant("1", "2026-10-01")
                + participant("2", "2026-10-01", qualified="0")
                + participant("3", "2026-10-01", app_id="")
                + participant("4", "", interview="2026-10-05"))
        ps = nr.participants_from_rows(rows)
        self.assertEqual(sorted(p["record_id"] for p in ps), ["1", "4"])
        p4 = next(p for p in ps if p["record_id"] == "4")
        self.assertIsNone(p4["start_date"])
        self.assertEqual(p4["interview_date"], date(2026, 10, 5))


class Counting(unittest.TestCase):
    def setUp(self):
        self.rows = (
            participant("1", "2026-09-10", race=(5,), hisp=(1,))
            + participant("2", "2026-10-02", race=(3,), hisp=(2,))
            + participant("3", "2026-11-20", race=(2, 5), hisp=(1,))
            + participant("4", "2026-12-05", interview="2026-11-28", race=(7,), hisp=(6,))
            + participant("5", "2027-01-11", interview="2026-12-15", race=(1,), hisp=(5,))
        )
        self.ps = nr.participants_from_rows(self.rows)

    def test_cumulative_started_vs_enrolled(self):
        dec1 = date(2026, 12, 1)
        started = nr.counts(self.ps, dec1, "started")
        self.assertEqual((started["total"], started["racial"], started["hispanic"]), (3, 2, 1))
        enrolled = nr.counts(self.ps, dec1, "enrolled")
        # #4 interviewed Nov 28 but starts Dec 5: enrolled counts it, started does not.
        self.assertEqual(enrolled["total"], 4)
        self.assertEqual(enrolled["raceUnknown"], 1)
        self.assertEqual(enrolled["ethnicityUnknown"], 1)

    def test_window_counts_only_the_window(self):
        c = nr.counts(self.ps, date(2026, 12, 18), "started", since=date(2026, 11, 18))
        self.assertEqual(c["total"], 2)  # #3 (Nov 20) and #4 (Dec 5)

    def test_period_rows_kinds_and_actuals(self):
        rows = nr.period_rows(self.ps, date(2026, 12, 18), "started")
        by = {r["period"]: r for r in rows}
        self.assertEqual(by["2026-12-01"]["kind"], "past")
        self.assertEqual(by["2026-12-01"]["actuals"]["total"], 3)
        self.assertEqual(by["2026-12-01"]["entered"], {"total": 30, "racial": 13, "hispanic": 3})
        self.assertEqual(by["2027-01-01"]["kind"], "pending")
        self.assertEqual(by["2027-01-01"]["actuals"]["total"], 4)  # as of today, provisional
        self.assertAlmostEqual(by["2027-01-01"]["ratios"]["total"], 4 / 58, places=3)
        self.assertEqual(by["2027-02-01"]["kind"], "future")
        self.assertIsNone(by["2027-02-01"]["actuals"])
        self.assertIsNone(by["2025-04-01"]["ratios"]["total"])  # zero target -> no ratio

    def test_month_helpers(self):
        self.assertEqual(nr.month_bounds("2026-12"), (date(2026, 12, 1), date(2026, 12, 31)))
        self.assertEqual(nr.month_bounds("2027-02"), (date(2027, 2, 1), date(2027, 2, 28)))
        with self.assertRaises(ValueError):
            nr.month_bounds("2026-13")
        # Nearest 1st decides: before the 16th -> previous month, from the 16th -> this month.
        self.assertEqual(nr.default_report_month(date(2026, 12, 18)), "2026-12")
        self.assertEqual(nr.default_report_month(date(2026, 12, 3)), "2026-11")
        # 31-day month: Jan 16 is 15 days past Jan 1 and 16 before Feb 1 -> still December.
        self.assertEqual(nr.default_report_month(date(2027, 1, 16)), "2026-12")
        self.assertEqual(nr.default_report_month(date(2027, 1, 17)), "2027-01")

    def test_report_for_a_completed_month_uses_month_end(self):
        rep = nr.build_report(self.rows, "2026-11", date(2026, 12, 18), "started")
        self.assertEqual(rep["asOf"], "2026-11-30")
        self.assertFalse(rep["monthPartial"])
        self.assertEqual(rep["monthNew"]["total"], 1)  # #3 started Nov 20
        self.assertEqual(rep["pendingPeriod"], "2026-12-01")
        self.assertEqual(rep["cumulative"]["total"], 3)

    def test_report_shape(self):
        rep = nr.build_report(self.rows, "2026-12", date(2026, 12, 18), "started")
        self.assertEqual(rep["asOf"], "2026-12-18")
        self.assertTrue(rep["monthPartial"])
        self.assertEqual(rep["monthNew"]["total"], 1)  # #4 started Dec 5
        self.assertEqual(rep["pendingPeriod"], "2027-01-01")
        self.assertEqual([e["key"] for e in rep["entryTable"]], ["total", "racial", "hispanic"])
        self.assertEqual(rep["entryTable"][0]["actual"], 4)
        self.assertEqual(rep["scheduledFuture"], 1)
        self.assertEqual(rep["cumulativeOtherBasis"]["total"], 5)
        self.assertEqual([m["month"] for m in rep["monthly"]],
                         ["2026-08", "2026-09", "2026-10", "2026-11", "2026-12"])
        self.assertTrue(rep["monthly"][-1]["partial"])
        with self.assertRaises(ValueError):
            nr.build_report(self.rows, "2026-12", date(2026, 12, 18), "bogus")


class Comment(unittest.TestCase):
    def test_comment_mentions_window_cumulative_targets_and_pace(self):
        ps = nr.participants_from_rows(
            participant("1", "2026-09-10") + participant("2", "2026-12-02", race=(3,), hisp=(2,))
            + participant("3", "2027-01-11", interview="2026-12-10"))
        text = nr.build_comment(ps, "2026-12", date(2026, 12, 18), "started")
        self.assertIn("In December 2026 (through December 18, 2026), 1 participant began participation", text)
        self.assertIn("(1 racial minority, 1 Hispanic)", text)
        self.assertIn("1 enrolled participant is scheduled to begin in January 2027", text)
        self.assertIn("2 total, 1 racial minority, 1 Hispanic", text)
        self.assertIn("targets of 58, 19 and 13", text)
        self.assertIn("so far this month puts December on pace for about 2, below the", text)
        self.assertNotIn("declined", text)  # nobody unknown -> no parenthetical
        # A completed month reads as a whole month, no projection.
        done = nr.build_comment(ps, "2026-11", date(2026, 12, 18), "started")
        self.assertIn("In November 2026, 0 participants began participation", done)
        self.assertIn("November's 0 is below the", done)
        self.assertNotIn("through", done)

    def test_unknown_parenthetical_only_when_needed(self):
        ps = nr.participants_from_rows(participant("1", "2026-09-10", race=(7,)))
        text = nr.build_comment(ps, "2026-12", date(2026, 12, 18), "started")
        self.assertIn("1 participant declined to report race; counted in the total only", text)
        self.assertNotIn("ethnicity", text)


if __name__ == "__main__":
    unittest.main()
