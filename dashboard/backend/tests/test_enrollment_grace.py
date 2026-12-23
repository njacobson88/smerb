"""Enrollment-link grace window: a resent link no longer kills the previous
email for 24 h; only the two most recent secrets are ever honoured."""
import os
import sys
import unittest
from datetime import datetime, timedelta, timezone

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import enrollment_grace as g  # noqa: E402

T0 = datetime(2026, 12, 22, 16, 22, 22, tzinfo=timezone.utc)


class Rotation(unittest.TestCase):
    def test_first_issue_has_no_previous(self):
        p = g.rotation_payload(None, "h1", T0)
        self.assertEqual(p, {g.CURRENT_KEY: "h1", g.CURRENT_AT_KEY: T0})

    def test_resend_keeps_the_old_hash_as_previous_with_rotation_time(self):
        t1 = T0 + timedelta(minutes=3)
        p = g.rotation_payload({g.CURRENT_KEY: "h1"}, "h2", t1)
        self.assertEqual(p[g.CURRENT_KEY], "h2")
        self.assertEqual(p[g.PREVIOUS_KEY], "h1")
        self.assertEqual(p[g.PREVIOUS_ROTATED_AT_KEY], t1)

    def test_third_send_drops_the_first_secret(self):
        t1, t2 = T0 + timedelta(minutes=3), T0 + timedelta(hours=2)
        rec = {g.CURRENT_KEY: "h1"}
        rec.update(g.rotation_payload(rec, "h2", t1))
        rec.update(g.rotation_payload(rec, "h3", t2))
        self.assertEqual(g.candidate_hashes(rec, t2 + timedelta(minutes=1)), ["h3", "h2"])


class Candidates(unittest.TestCase):
    def setUp(self):
        self.t1 = T0 + timedelta(minutes=3)  # second send at 11:25:50
        self.rec = {g.CURRENT_KEY: "h2", g.PREVIOUS_KEY: "h1", g.PREVIOUS_ROTATED_AT_KEY: self.t1}

    def test_the_130389330_case_one_second_after_the_resend(self):
        self.assertEqual(g.candidate_hashes(self.rec, self.t1 + timedelta(seconds=1)), ["h2", "h1"])

    def test_previous_still_valid_at_23h_gone_after_24h(self):
        self.assertIn("h1", g.candidate_hashes(self.rec, self.t1 + timedelta(hours=23)))
        self.assertEqual(g.candidate_hashes(self.rec, self.t1 + timedelta(hours=24, seconds=1)), ["h2"])

    def test_previous_without_rotation_time_is_ignored(self):
        rec = {g.CURRENT_KEY: "h2", g.PREVIOUS_KEY: "h1"}
        self.assertEqual(g.candidate_hashes(rec, self.t1), ["h2"])

    def test_naive_datetimes_and_iso_strings_are_accepted(self):
        rec = {g.CURRENT_KEY: "h2", g.PREVIOUS_KEY: "h1",
               g.PREVIOUS_ROTATED_AT_KEY: self.t1.replace(tzinfo=None).isoformat()}
        self.assertEqual(g.candidate_hashes(rec, self.t1.replace(tzinfo=None) + timedelta(hours=1)), ["h2", "h1"])

    def test_no_record_or_no_hash(self):
        self.assertEqual(g.candidate_hashes(None, T0), [])
        self.assertEqual(g.candidate_hashes({}, T0), [])


if __name__ == "__main__":
    unittest.main()
