"""The dashboard, HTML summary and PDF must show the SAME safety plan the
participant sees in the app — all seven steps, same titles. Step 3 ("People &
Places for Distraction"), Step 6 and Step 7 were missing from the dashboard
until 2026-12-07 (reported by study staff)."""
import os
import re
import tempfile
import unittest

os.environ.setdefault("ENVIRONMENT", "prod")

import risk_assessment as ra  # noqa: E402

FULL_PLAN = {
    "warningSigns": ["Isolating from friends", "Not sleeping"],
    "copingStrategies": ["Go for a walk"],
    "distractionContacts": [{"name": "Sam", "phone": None}, {"name": "Alex", "phone": "603-555-0100"}],
    "distractionPlaces": [{"name": "The library"}, {"name": "Coffee shop on Main St"}],
    "supportContacts": [{"name": "Mom", "phone": "603-555-0101"}],
    "clinicianName": "Dr. Lee", "clinicianPhone": "603-555-0102", "clinicianErContact": "N/a",
    "localErName": "DHMC ED", "localErPhone": "603-650-5000", "localErAddress": "1 Medical Center Dr",
    "erServiceNumber": "911",
    "environmentSafety": ["Lock up medication"],
    "reasonsToLive": "My dog & my sister",   # REDCap stores this as ONE string
}


class TestSafetyPlanSections(unittest.TestCase):
    def test_all_seven_steps_in_app_order_with_app_titles(self):
        titles = [t for t, _ in ra.safety_plan_sections(FULL_PLAN)]
        self.assertEqual(titles, ra.SAFETY_PLAN_STEP_TITLES)
        self.assertEqual(titles[2], "Step 3: People & Places for Distraction")

    def test_step3_lists_people_then_places_and_tolerates_missing_phone(self):
        sections = dict(ra.safety_plan_sections(FULL_PLAN))
        self.assertEqual(sections["Step 3: People & Places for Distraction"],
                         ["Sam", "Alex — 603-555-0100", "Place: The library", "Place: Coffee shop on Main St"])

    def test_step5_combines_clinician_er_and_emergency_number_and_hides_na(self):
        step5 = dict(ra.safety_plan_sections(FULL_PLAN))["Step 5: Professionals & Crisis Resources"]
        self.assertEqual(step5, ["Clinician: Dr. Lee — 603-555-0102",
                                 "Local ER: DHMC ED — 603-650-5000 — 1 Medical Center Dr",
                                 "Emergency services: 911"])

    def test_reasons_to_live_string_becomes_one_line(self):
        self.assertEqual(dict(ra.safety_plan_sections(FULL_PLAN))["Step 7: My Reasons for Living"],
                         ["My dog & my sister"])

    def test_empty_steps_are_omitted_and_empty_plan_gives_nothing(self):
        self.assertEqual(ra.safety_plan_sections(None), [])
        self.assertEqual(ra.safety_plan_sections({}), [])
        only_step3 = {"distractionPlaces": [{"name": "Park"}], "distractionContacts": [], "warningSigns": [""]}
        self.assertEqual(ra.safety_plan_sections(only_step3),
                         [("Step 3: People & Places for Distraction", ["Place: Park"])])


class TestRenderersUseEveryStep(unittest.TestCase):
    assessment = {"participantId": "123456789", "riskLevel": "low", "safetyPlan": FULL_PLAN,
                  "generatedAt": "2026-12-07T18:00:00", "emaScore": 0, "cssrsSeverity": 0,
                  "imminentRisk": False, "latestEma": None, "latestCssrs": None,
                  "alertHistory": [], "safetyConfirmations": [], "contactInfo": {}}

    def test_html_has_all_steps_and_escapes(self):
        out = ra.build_risk_assessment_html(self.assessment)
        for title in ra.SAFETY_PLAN_STEP_TITLES:
            self.assertIn(f"<h3>{title.replace('&', '&amp;')}</h3>", out, title)
        self.assertIn("<li>Place: The library</li>", out)
        self.assertIn("<li>Sam</li>", out)                       # no dangling " — "
        self.assertIn("My dog &amp; my sister", out)             # escaped, not raw

    def test_pdf_builds_and_contains_step3(self):
        with tempfile.TemporaryDirectory() as d:
            path = os.path.join(d, "ra.pdf")
            ra.build_risk_assessment_pdf(self.assessment, path)
            self.assertGreater(os.path.getsize(path), 1000)
            try:
                from pypdf import PdfReader
            except ImportError:  # fall back to a build-only check
                return
            text = "".join(p.extract_text() or "" for p in PdfReader(path).pages)
            for needle in ("Step 3: People & Places for Distraction", "Place: The library", "Sam",
                           "Step 6: Making My Environment Safe", "Step 7: My Reasons for Living"):
                self.assertIn(needle, text, needle)


if __name__ == "__main__":
    unittest.main()
