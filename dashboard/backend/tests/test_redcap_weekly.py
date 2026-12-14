"""Unit tests for weekly-survey completion + reminder derivation from REDCap.

These run against fixtures shaped like real `weekly_survey_arm_1` exports, so the
release-window logic can be exercised without hitting the live project.
"""
import os
import sys
import unittest
from datetime import datetime

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from redcap_weekly import (  # noqa: E402
    WEEKLY_SURVEY_INSTRUMENTS,
    WEEKLY_SURVEY_QUESTIONNAIRES,
    REMINDER_FIELDS,
    parse_redcap_timestamp,
    parse_choices,
    strip_html,
    summarize_reminders,
    summarize_weekly_survey,
    summarize_weekly_survey_instance,
    current_survey_window,
)

NOW = datetime(2026, 9, 24, 12, 0, 0)


def instance_row(number, day, completed_instruments=None, event="weekly_survey_arm_1"):
    """Build a repeat-instance row; by default the whole battery is finished."""
    done = WEEKLY_SURVEY_INSTRUMENTS if completed_instruments is None else completed_instruments
    row = {
        "record_id": "194203310.BM",
        "redcap_event_name": event,
        "redcap_repeat_instance": number,
    }
    for instrument in WEEKLY_SURVEY_INSTRUMENTS:
        if instrument in done:
            row[f"{instrument}_complete"] = "2"
            row[f"{instrument}_timestamp"] = f"{day} 11:45:00"
        else:
            row[f"{instrument}_complete"] = "0"
            row[f"{instrument}_timestamp"] = ""
    return row


class TestTimestampParsing(unittest.TestCase):
    def test_parses_to_utc(self):
        # 2026-09-21 is EDT (UTC-4), so noon local is 16:00 UTC.
        parsed = parse_redcap_timestamp("2026-09-21 12:00:00")
        self.assertEqual(parsed.hour, 16)
        self.assertEqual(parsed.date(), datetime(2026, 9, 21).date())

    def test_not_completed_sentinel_is_not_a_time(self):
        self.assertIsNone(parse_redcap_timestamp("[not completed]"))

    def test_blank_and_non_string(self):
        self.assertIsNone(parse_redcap_timestamp(""))
        self.assertIsNone(parse_redcap_timestamp(None))
        self.assertIsNone(parse_redcap_timestamp(12345))


class TestInstanceSummary(unittest.TestCase):
    def test_full_battery_is_complete(self):
        s = summarize_weekly_survey_instance(instance_row(2, "2026-09-21"))
        self.assertTrue(s["complete"])
        self.assertEqual(s["status"], "completed")
        self.assertTrue(s["resourcesSubmitted"])
        self.assertEqual(s["instrumentsCompleted"], len(WEEKLY_SURVEY_QUESTIONNAIRES))
        self.assertEqual(s["instrumentsTotal"], 10)
        self.assertEqual(len(s["instruments"]), 11)
        self.assertEqual([i["instrument"] for i in s["instruments"] if not i["questionnaire"]],
                         ["wkly_resources"])

    def test_first_instrument_only_is_partial(self):
        s = summarize_weekly_survey_instance(
            instance_row(2, "2026-09-18", completed_instruments=["phq_9"]))
        self.assertFalse(s["complete"])
        self.assertEqual(s["status"], "partial")
        self.assertEqual(s["instrumentsCompleted"], 1)
        self.assertIsNone(s["completedAt"])

    def test_final_instrument_alone_counts_as_finished(self):
        # wkly_resources is served last; reaching it means they got through.
        s = summarize_weekly_survey_instance(
            instance_row(3, "2026-09-22", completed_instruments=["wkly_resources"]))
        self.assertTrue(s["complete"])
        self.assertIsNotNone(s["completedAt"])

    def test_all_questionnaires_without_resources_page_is_complete(self):
        # 2026-11-02: participants close the resources page without pressing
        # Submit; the survey itself is done once SWLS (the last measure) is in.
        s = summarize_weekly_survey_instance(
            instance_row(1, "2026-10-29", completed_instruments=WEEKLY_SURVEY_QUESTIONNAIRES))
        self.assertTrue(s["complete"])
        self.assertEqual(s["status"], "completed")
        self.assertFalse(s["resourcesSubmitted"])
        self.assertEqual(s["instrumentsCompleted"], 10)
        self.assertEqual(s["instrumentsTotal"], 10)
        # Finished when SWLS was submitted (2026-10-29 11:45 EDT = 15:45 UTC).
        self.assertEqual(s["completedAt"], "2026-10-29T15:45:00Z")

    def test_resources_timestamp_wins_when_submitted(self):
        row = instance_row(1, "2026-10-29")
        row["wkly_resources_timestamp"] = "2026-10-29 11:50:00"
        s = summarize_weekly_survey_instance(row)
        self.assertEqual(s["completedAt"], "2026-10-29T15:50:00Z")

    def test_nine_of_ten_is_still_partial(self):
        s = summarize_weekly_survey_instance(
            instance_row(1, "2026-10-29", completed_instruments=WEEKLY_SURVEY_QUESTIONNAIRES[:-1]))
        self.assertFalse(s["complete"])
        self.assertEqual(s["status"], "partial")
        self.assertEqual(s["instrumentsCompleted"], 9)

    def test_unverified_resources_page_does_not_complete(self):
        row = instance_row(1, "2026-10-29", completed_instruments=["phq_9"])
        row["wkly_resources_complete"] = "1"
        s = summarize_weekly_survey_instance(row)
        self.assertFalse(s["complete"])


class TestReleaseWindow(unittest.TestCase):
    """The battery opens Thursday 08:00 ET and closes 48 h later (Saturday 08:00 ET).
    2026-09-24 is a Thursday; EDT = UTC-4, so 08:00 ET = 12:00 UTC."""

    def test_window_while_open(self):
        w = current_survey_window(datetime(2026, 9, 25, 12, 0))          # Friday noon UTC
        self.assertEqual(w["opensAt"], datetime(2026, 9, 24, 12, 0))
        self.assertEqual(w["closesAt"], datetime(2026, 9, 26, 12, 0))
        self.assertTrue(w["isOpen"])

    def test_window_at_boundaries(self):
        self.assertTrue(current_survey_window(datetime(2026, 9, 24, 12, 0))["isOpen"])    # opens exactly now
        self.assertFalse(current_survey_window(datetime(2026, 9, 24, 11, 59))["isOpen"])  # Thursday before 08:00 ET
        self.assertEqual(current_survey_window(datetime(2026, 9, 24, 11, 59))["opensAt"], datetime(2026, 9, 17, 12, 0))
        self.assertFalse(current_survey_window(datetime(2026, 9, 26, 12, 0))["isOpen"])   # closes exactly now

    def test_window_after_close_points_at_the_week_that_just_closed(self):
        w = current_survey_window(datetime(2026, 9, 28, 15, 0))          # Monday
        self.assertEqual(w["opensAt"], datetime(2026, 9, 24, 12, 0))
        self.assertFalse(w["isOpen"])

    def test_window_in_winter_uses_est(self):
        w = current_survey_window(datetime(2026, 12, 11, 15, 0))          # Friday, EST = UTC-5
        self.assertEqual(w["opensAt"], datetime(2026, 12, 10, 13, 0))
        self.assertEqual(w["closesAt"], datetime(2026, 12, 12, 13, 0))


class TestWeeklyWindow(unittest.TestCase):
    FRIDAY = datetime(2026, 9, 25, 12, 0, 0)     # window open (Thu 24 08:00 ET -> Sat 26 08:00 ET)
    MONDAY = datetime(2026, 9, 28, 15, 0, 0)     # window closed; describes Thu 24 -> Sat 26

    def test_completed_inside_window(self):
        rows = [instance_row(1, "2026-09-24")]   # Thursday 11:45 ET
        s = summarize_weekly_survey(rows, now=self.FRIDAY)
        self.assertEqual(s["status"], "completed")
        self.assertTrue(s["completedInWindow"])
        self.assertEqual(s["currentInstance"], 1)
        self.assertEqual(s["windowStart"], "2026-09-24T12:00:00Z")
        self.assertEqual(s["windowEnd"], "2026-09-26T12:00:00Z")

    def test_saturday_completion_belongs_to_that_week_not_the_next(self):
        # The bug: finished Saturday 07:30 ET for week N; the rolling 7-day
        # window then reported week N+1 (Thursday) as already completed.
        rows = [{**instance_row(1, "2026-09-19"), **{f"{i}_timestamp": "2026-09-19 07:30:00" for i in WEEKLY_SURVEY_INSTRUMENTS}}]
        s = summarize_weekly_survey(rows, now=self.FRIDAY)
        self.assertEqual(s["status"], "none")
        self.assertFalse(s["completedInWindow"])
        self.assertEqual(s["totalCompleted"], 1)
        self.assertEqual(s["lastCompletedInstance"], 1)
        self.assertTrue(s["windowOpen"])
        self.assertIn("open until Saturday", s["weekly_survey_line"])

    def test_completed_last_week_seen_on_monday_after_close(self):
        rows = [instance_row(1, "2026-09-25")]   # Friday, inside the window that just closed
        s = summarize_weekly_survey(rows, now=self.MONDAY)
        self.assertEqual(s["status"], "completed")
        self.assertFalse(s["windowOpen"])

    def test_missed_week_seen_on_monday(self):
        rows = [instance_row(1, "2026-09-18")]   # the week before
        s = summarize_weekly_survey(rows, now=self.MONDAY)
        self.assertEqual(s["status"], "none")
        self.assertFalse(s["windowOpen"])
        self.assertIn("Not completed this week", s["weekly_survey_line"])

    def test_completed_only_outside_window(self):
        rows = [instance_row(1, "2026-09-10")]
        s = summarize_weekly_survey(rows, now=self.FRIDAY)
        self.assertEqual(s["status"], "none")
        self.assertFalse(s["completedInWindow"])
        self.assertEqual(s["totalCompleted"], 1)
        self.assertEqual(s["lastCompletedInstance"], 1)

    def test_started_but_unfinished_inside_window(self):
        rows = [instance_row(2, "2026-09-24", completed_instruments=WEEKLY_SURVEY_INSTRUMENTS[:2])]
        s = summarize_weekly_survey(rows, now=self.FRIDAY)
        self.assertEqual(s["status"], "partial")
        self.assertTrue(s["startedInWindow"])
        self.assertEqual(s["instrumentsCompleted"], 2)

    def test_the_reported_shape_reads_as_completed(self):
        rows = [instance_row(3, "2026-09-25")]
        s = summarize_weekly_survey(rows, now=self.FRIDAY)
        self.assertEqual(s["weekly_survey_status"], "Completed")
        self.assertIn("Sep 25", s["weekly_survey_detail"])
        self.assertIn("✅", s["weekly_survey_line"])

    def test_no_weekly_data_at_all(self):
        s = summarize_weekly_survey([], now=self.FRIDAY)
        self.assertEqual(s["status"], "none")
        self.assertEqual(s["totalCompleted"], 0)
        self.assertIsNone(s["currentInstance"])
        self.assertEqual(s["instances"], [])

    def test_other_events_are_ignored(self):
        rows = [instance_row(1, "2026-09-24", event="interview_arm_1")]
        s = summarize_weekly_survey(rows, now=self.FRIDAY)
        self.assertEqual(s["status"], "none")

    def test_instances_are_newest_first(self):
        rows = [instance_row(1, "2026-09-10"), instance_row(2, "2026-09-24")]
        s = summarize_weekly_survey(rows, now=self.FRIDAY)
        self.assertEqual([i["instance"] for i in s["instances"]], [2, 1])

    def test_email_variables_always_present(self):
        for rows in ([], [instance_row(1, "2026-09-10")], [instance_row(1, "2026-09-24")]):
            s = summarize_weekly_survey(rows, now=self.FRIDAY)
            for key in ("weekly_survey_status", "weekly_survey_detail", "weekly_survey_line"):
                self.assertIsInstance(s[key], str)
                self.assertTrue(s[key])

    def test_window_days_argument_is_ignored(self):
        rows = [instance_row(1, "2026-09-21")]   # Monday: inside 7 days, outside the release window
        s = summarize_weekly_survey(rows, now=self.FRIDAY, window_days=7)
        self.assertEqual(s["status"], "none")

    def test_internal_keys_are_not_serialized(self):
        s = summarize_weekly_survey([instance_row(1, "2026-09-24")], now=self.FRIDAY)
        for inst in s["instances"]:
            self.assertFalse(any(k.startswith("_") for k in inst))


class TestReminders(unittest.TestCase):
    def test_empty_record_lists_every_switch_as_unset(self):
        s = summarize_reminders(None)
        self.assertFalse(s["hasData"])
        self.assertEqual(s["setCount"], 0)
        self.assertEqual(len(s["reminders"]), len(REMINDER_FIELDS))
        self.assertTrue(all(r["valueLabel"] == "Not set" for r in s["reminders"]))

    def test_send_and_cancel_are_distinguished(self):
        s = summarize_reminders({
            "reminder_wkly": "1",
            "reminder_exit": "0",
            "reminders_complete": "2",
            "reminders_timestamp": "2026-09-20 09:00:00",
        })
        by_field = {r["field"]: r for r in s["reminders"]}
        self.assertTrue(by_field["reminder_wkly"]["send"])
        self.assertEqual(by_field["reminder_wkly"]["valueLabel"], "Send")
        self.assertTrue(by_field["reminder_exit"]["cancelled"])
        self.assertEqual(by_field["reminder_exit"]["valueLabel"], "Cancel")
        self.assertEqual(s["setCount"], 2)
        self.assertTrue(s["hasData"])
        self.assertIsNotNone(s["updatedAt"])

    def test_redcap_labels_override_static_fallback(self):
        s = summarize_reminders({"reminder_wkly": "1"},
                                labels={"reminder_wkly": "Weekly nudge (renamed)"})
        self.assertEqual(s["reminders"][0]["label"], "Weekly nudge (renamed)")

    def test_unknown_code_falls_back_to_raw_value(self):
        s = summarize_reminders({"reminder_wkly": "7"})
        self.assertEqual(s["reminders"][0]["valueLabel"], "7")
        self.assertFalse(s["reminders"][0]["send"])


class TestMetadataParsing(unittest.TestCase):
    def test_strip_html(self):
        self.assertEqual(
            strip_html('<div class="rich-text-field-label"><p>ELIGIBLE</p></div>'),
            "ELIGIBLE")

    def test_parse_choices(self):
        self.assertEqual(parse_choices("1, Send | 0, Cancel"),
                         {"1": "Send", "0": "Cancel"})

    def test_parse_choices_tolerates_trailing_comma(self):
        # `participant_welcome_manual` is literally defined as "1, Send, | 0, Cancel".
        self.assertEqual(parse_choices("1, Send, | 0, Cancel"),
                         {"1": "Send", "0": "Cancel"})


if __name__ == "__main__":
    unittest.main()
