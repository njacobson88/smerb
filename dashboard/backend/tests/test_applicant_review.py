"""Applicant fraud-review flags (PI request 2026-12-09). The three staff-caught
cases are reproduced in masked form: 1048/1049 = one phone, two names, 9 min
apart; 1756 = surname that is a first name. Nothing here touches REDCap."""
import os
import sys
import unittest
from datetime import datetime

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

import applicant_review as ar  # noqa: E402

NAMES = ar.SEED_FIRST_NAMES
SECRET = "test-secret"


def rec(rid, otp="2125550100", contact=None, email="someone@gmail.com", first="Ana", last="Rivera", ts="2026-12-06 03:20:00", **kw):
    d = {"record_id": rid, "otp_phone": otp, "subj_phone": contact if contact is not None else otp,
         "subj_email": email, "subj_first_name": first, "subj_last_name": last,
         "verification_timestamp": ts}
    d.update(kw)
    return d


class Helpers(unittest.TestCase):
    def test_canonical_email_gmail_dots_and_tags(self):
        self.assertEqual(ar.canonical_email("Jo.Hn+x@Gmail.com"), "john@gmail.com")
        self.assertEqual(ar.canonical_email("a.b+tag@outlook.com"), "a.b@outlook.com")
        self.assertEqual(ar.canonical_email("nope"), "")

    def test_email_digits(self):
        self.assertEqual(ar.email_digit_count("abc123@x.com"), 3)
        self.assertEqual(ar.email_digit_count(""), 0)

    def test_normalize_name(self):
        self.assertEqual(ar.normalize_name(" Mary-Ann ", "O'Neil"), "mary ann o neil")
        self.assertEqual(ar.normalize_name("", "", "Jo Smith"), "jo smith")

    def test_phone_basic_us_and_foreign(self):
        us = ar.phone_basic("(212) 555-0100")
        self.assertEqual(us["region"], "US")
        uk = ar.phone_basic("+44 20 7946 0958")
        self.assertEqual(uk["region"], "GB")
        self.assertTrue(uk["valid"])
        self.assertIsNone(ar.phone_basic("")["valid"])

    def test_private_ip(self):
        self.assertTrue(ar.is_private_ip("10.248.88.37"))
        self.assertFalse(ar.is_private_ip("96.63.217.74"))
        self.assertFalse(ar.is_private_ip("garbage"))


class NamePattern(unittest.TestCase):
    def test_two_first_names_flags(self):
        self.assertIsNotNone(ar.name_pattern_flag("Jacob", "John", NAMES))
        self.assertIsNotNone(ar.name_pattern_flag("Daniel", "Samuel", NAMES))

    def test_ordinary_surname_does_not_flag(self):
        self.assertIsNone(ar.name_pattern_flag("Jacob", "Rivera", NAMES))
        self.assertIsNone(ar.name_pattern_flag("Jacob", "Nguyen-Smith", NAMES))

    def test_common_surnames_exempt(self):
        # Morgan, James, Taylor are given names but also top US surnames.
        self.assertIsNone(ar.name_pattern_flag("Ava", "Morgan", NAMES))
        self.assertIsNone(ar.name_pattern_flag("Ava", "James", NAMES))

    def test_repeated_name_flags(self):
        self.assertIsNotNone(ar.name_pattern_flag("Chris", "Chris", NAMES))

    def test_blank_safe(self):
        self.assertIsNone(ar.name_pattern_flag("", "John", NAMES))
        self.assertIsNone(ar.name_pattern_flag("Jacob", None, NAMES))

    def test_build_first_names_adds_roster_names(self):
        roster = [{"subj_first_name": "Zorblat"}, {"subj_first_name": "zorblat"}, {"subj_first_name": "Onceonly"}]
        names = ar.build_first_names(roster)
        self.assertIn("zorblat", names)
        self.assertNotIn("onceonly", names)
        self.assertIn("jacob", names)


class DisposableEmail(unittest.TestCase):
    BLOCK = frozenset({"mailinator.com", "tempmail.dev", "sharklasers.com"})

    def test_exact_and_subdomain_match(self):
        self.assertEqual(ar.disposable_domain_match("mailinator.com", self.BLOCK), "mailinator.com")
        self.assertEqual(ar.disposable_domain_match("abc.tempmail.dev", self.BLOCK), "tempmail.dev")
        self.assertIsNone(ar.disposable_domain_match("gmail.com", self.BLOCK))
        self.assertIsNone(ar.disposable_domain_match("", self.BLOCK))

    def test_bundled_list_loads(self):
        doms = ar.load_disposable_domains()
        self.assertGreater(len(doms), 5000)
        self.assertIn("mailinator.com", doms)
        self.assertNotIn("gmail.com", doms)
        self.assertNotIn("icloud.com", doms)
        self.assertNotIn("dartmouth.edu", doms)

    def test_missing_file_is_empty(self):
        self.assertEqual(ar.load_disposable_domains("/nonexistent/list.conf"), frozenset())


class BrowserSignals(unittest.TestCase):
    def test_tz_classification(self):
        self.assertTrue(ar.tz_is_us("America/New_York 300"))
        self.assertTrue(ar.tz_is_us("Pacific/Honolulu 600"))
        self.assertTrue(ar.tz_is_us("America/Puerto_Rico 240"))
        self.assertFalse(ar.tz_is_us("Africa/Lagos -60"))
        self.assertFalse(ar.tz_is_us("America/Toronto 300"))
        self.assertFalse(ar.tz_is_us("America/Sao_Paulo -180"))
        self.assertFalse(ar.tz_is_us("Europe/London 0"))
        self.assertTrue(ar.tz_is_us("America/Indiana/Indianapolis 300"))
        self.assertTrue(ar.tz_is_us("US/Eastern 300"))
        # the landing page sends "zone|offset"
        self.assertTrue(ar.tz_is_us("America/Indiana/Indianapolis|300"))
        self.assertFalse(ar.tz_is_us("Europe/Berlin|-60"))
        self.assertTrue(ar.tz_is_us("America/New_York"))
        self.assertIsNone(ar.tz_is_us(""))
        self.assertIsNone(ar.tz_is_us("UTC 0"))
        self.assertIsNone(ar.tz_is_us("Etc/GMT+5 300"))

    def test_lang(self):
        self.assertTrue(ar.lang_is_english("en-US"))
        self.assertTrue(ar.lang_is_english("en"))
        self.assertFalse(ar.lang_is_english("fr-FR"))
        self.assertIsNone(ar.lang_is_english(""))

    def test_ua_platform_and_mismatch(self):
        ios = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 Mobile/15E148 Safari/604.1"
        android = "Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 Chrome/120 Mobile Safari/537.36"
        win = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/120 Safari/537.36"
        self.assertEqual(ar.ua_platform(ios), "ios")
        self.assertEqual(ar.ua_platform(android), "android")
        self.assertEqual(ar.ua_platform(win), "desktop")
        self.assertIsNone(ar.device_mismatch(ios, "0"))
        self.assertIsNotNone(ar.device_mismatch(android, "0"))
        self.assertIsNotNone(ar.device_mismatch(win, "1"))
        self.assertIsNone(ar.device_mismatch(win, ""))
        self.assertIsNone(ar.device_mismatch("", "0"))

    def test_fingerprint_matches(self):
        fp = "a" * 64
        prior = rec("1", first="Alpha", last="One", fr_fingerprint=fp)
        unnamed = rec("2", first="", last="", email="", fr_fingerprint=fp)
        me = rec("3", first="Beta", last="Two", fr_fingerprint=fp)
        m = ar.find_fingerprint_matches(me, [prior, unnamed, me])
        self.assertEqual([x["record_id"] for x in m], ["1", "2"])
        self.assertFalse(m[0]["same_name"])
        self.assertTrue(m[1]["same_name"] and m[1]["unnamed"])
        self.assertEqual(ar.find_fingerprint_matches(rec("4", fr_fingerprint="short"), [prior]), [])


class Duplicates(unittest.TestCase):
    def test_same_phone_different_name_is_hard_flag(self):
        # 1048 / 1049 shape: one OTP phone, two names, 9 minutes apart.
        prior = rec("1048", otp="3475550100", email="first.name001@gmail.com", first="Alpha", last="One", ts="2026-12-06 03:20:00")
        me = rec("1049", otp="3475550100", contact="2125550100", email="other.name002@gmail.com", first="Beta", last="Two", ts="2026-12-06 03:29:00")
        dups = ar.find_duplicates(me, [prior, me])
        self.assertEqual([d["record_id"] for d in dups], ["1048"])
        self.assertFalse(dups[0]["same_name"])
        self.assertEqual(dups[0]["matched_on"], ["phone"])

    def test_same_person_resubmission_is_soft(self):
        prior = rec("10", email="jo.doe@gmail.com", first="Jo", last="Doe")
        me = rec("11", email="JoDoe@gmail.com", first="Jo", last="Doe")
        dups = ar.find_duplicates(me, [prior])
        self.assertTrue(dups[0]["same_name"])
        self.assertIn("email", dups[0]["matched_on"])

    def test_contact_phone_matches_prior_otp_phone(self):
        prior = rec("10", otp="2125550100", first="A", last="B")
        me = rec("11", otp="9175550100", contact="2125550100", first="C", last="D")
        self.assertEqual(len(ar.find_duplicates(me, [prior])), 1)

    def test_no_match_when_phones_blank(self):
        self.assertEqual(ar.find_duplicates(rec("1", otp="", email=""), [rec("2", otp="", email="")]), [])


class Burst(unittest.TestCase):
    def test_counts_others_within_window(self):
        me = rec("5", ts="2026-12-06 03:20:00")
        roster = [rec(str(i), ts=f"2026-12-06 03:{15 + i:02d}:00") for i in range(1, 5)] + [rec("9", ts="2026-12-06 05:00:00"), me]
        self.assertEqual(ar.burst_size(me, roster), 4)

    def test_missing_timestamp(self):
        self.assertEqual(ar.burst_size(rec("5", ts=None), [rec("1")]), 0)


class SignedPayload(unittest.TestCase):
    def test_roundtrip(self):
        p = ar.sign_ip_payload({"ip": "96.63.217.74", "t": 1765300000, "country": "US", "proxy": False}, SECRET)
        self.assertNotIn(" ", p)
        self.assertEqual(ar.verify_ip_payload(p, SECRET, max_age_hours=10 ** 6)["ip"], "96.63.217.74")

    def test_tamper_rejected(self):
        p = ar.sign_ip_payload({"ip": "1.2.3.4", "t": 1765300000}, SECRET)
        body, mac = p.rsplit(".", 1)
        self.assertIsNone(ar.verify_ip_payload(body[:-2] + "AA." + mac, SECRET, max_age_hours=10 ** 6))
        self.assertIsNone(ar.verify_ip_payload(p, "other-secret", max_age_hours=10 ** 6))
        self.assertIsNone(ar.verify_ip_payload("", SECRET))
        self.assertIsNone(ar.verify_ip_payload("not.signed", SECRET))

    def test_stale_rejected(self):
        p = ar.sign_ip_payload({"ip": "1.2.3.4", "t": 1000}, SECRET)
        self.assertIsNone(ar.verify_ip_payload(p, SECRET, max_age_hours=1))


class Evaluate(unittest.TestCase):
    NOW = datetime(2026, 12, 9, 12, 0, 0)

    def ev(self, record, roster=(), **kw):
        kw.setdefault("first_names", NAMES)
        kw.setdefault("ip_secret", SECRET)
        kw.setdefault("now", self.NOW)
        kw.setdefault("disposable_domains", set())
        return ar.evaluate_record(record, list(roster) + [record], **kw)

    def test_clean_record_scores_zero(self):
        r = self.ev(rec("100"))
        self.assertEqual(r.score, 0)
        self.assertFalse(r.hold)
        self.assertEqual(r.fields[ar.F_HOLD], "0")
        self.assertEqual(r.fields[ar.F_NAME_PATTERN], "0")
        self.assertEqual(r.fields[ar.F_DUP_OTHER_NAME], "0")
        self.assertEqual(r.fields[ar.F_CHECKED_AT], "2026-12-09 12:00:00")
        self.assertNotIn(ar.F_PHONE_LINE_TYPE, r.fields)  # no lookup injected

    def test_case_1049_held_by_duplicate_alone(self):
        prior = rec("1048", otp="3475550100", email="alpha.one001@gmail.com", first="Alpha", last="One")
        me = rec("1049", otp="3475550100", contact="2125550100", email="beta.two002@gmail.com", first="Beta", last="Two",
                 ts="2026-12-06 03:29:00")
        r = self.ev(me, [prior])
        self.assertIn("dup_other_name", r.flags)
        self.assertIn("phone_mismatch", r.flags)
        self.assertTrue(r.hold)
        self.assertEqual(r.fields[ar.F_DUP_RECORDS], "1048")
        self.assertEqual(r.fields[ar.F_DUP_OTHER_NAME], "1")
        self.assertIn("1048", r.fields[ar.F_REASONS])

    def test_foreign_timezone_holds(self):
        r = self.ev(rec("50", fr_tz="Africa/Lagos -60"))
        self.assertEqual(set(r.flags), {"tz_non_us"})
        self.assertTrue(r.hold)
        self.assertEqual(r.fields[ar.F_TZ_NON_US], "1")

    def test_us_timezone_clean(self):
        r = self.ev(rec("51", fr_tz="America/Chicago 360", fr_lang="en-US"))
        self.assertEqual(r.score, 0)
        self.assertEqual(r.fields[ar.F_TZ_NON_US], "0")

    def test_tz_ip_mismatch_is_the_vpn_tell(self):
        p = ar.sign_ip_payload({"ip": "96.63.217.74", "t": 1, "country": "US", "proxy": False, "type": "Residential"}, SECRET)
        r = self.ev(rec("52", fr_ip_payload=p, fr_tz="Asia/Karachi -300"))
        self.assertIn("tz_ip_mismatch", r.flags)
        self.assertIn("tz_non_us", r.flags)

    def test_language_and_device_are_soft(self):
        win = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) Chrome/120"
        r = self.ev(rec("53", fr_lang="fr-FR", fr_ua=win, subj_device_type="0"))
        self.assertEqual(set(r.flags), {"lang_non_en", "device_mismatch"})
        self.assertTrue(r.hold)  # two soft flags
        r2 = self.ev(rec("54", fr_lang="es-US"))
        self.assertFalse(r2.hold)

    def test_fingerprint_other_name_holds(self):
        fp = "b" * 64
        prior = rec("60", otp="9995550100", email="p@gmail.com", first="Alpha", last="One", fr_fingerprint=fp)
        r = self.ev(rec("61", first="Beta", last="Two", fr_fingerprint=fp), [prior])
        self.assertIn("fingerprint_other_name", r.flags)
        self.assertTrue(r.hold)
        self.assertEqual(r.fields[ar.F_FP_RECORDS], "60")

    def test_fingerprint_same_name_soft_and_unnamed_unscored(self):
        fp = "c" * 64
        prior = rec("62", otp="9995550100", email="q@gmail.com", first="Ana", last="Rivera", fr_fingerprint=fp)
        r = self.ev(rec("63", first="Ana", last="Rivera", fr_fingerprint=fp), [prior])
        self.assertEqual(set(r.flags), {"fingerprint_same_name"})
        self.assertFalse(r.hold)
        unnamed = rec("64", otp="9995550100", email="", first="", last="", fr_fingerprint=fp)
        r2 = self.ev(rec("65", fr_fingerprint=fp), [unnamed])
        self.assertEqual(r2.score, 0)
        self.assertEqual(r2.fields[ar.F_FP_RECORDS], "64")

    def test_landing_page_payload_carries_browser_values(self):
        fp = "d" * 64
        p = ar.sign_ip_payload({"ip": "96.63.217.74", "t": 1, "country": "US", "proxy": False, "type": "Residential",
                                "tz": "Asia/Lagos -60", "lang": "fr-FR", "ua": "Mozilla/5.0 (Windows NT 10.0) Chrome/120",
                                "scr": "1920x1080x1", "fp": fp, "src": "fbclid=abc&utm_campaign=MA02-1"}, SECRET)
        prior = rec("70", otp="9995550100", email="z@gmail.com", first="Alpha", last="One",
                    fr_ip_payload=ar.sign_ip_payload({"ip": "1.1.1.1", "t": 1, "fp": fp}, SECRET))
        r = self.ev(rec("71", first="Beta", last="Two", subj_device_type="0", fr_ip_payload=p), [prior])
        self.assertEqual(set(r.flags), {"tz_non_us", "tz_ip_mismatch", "lang_non_en", "device_mismatch", "fingerprint_other_name"})
        self.assertEqual(r.fields[ar.F_TZ], "Asia/Lagos -60")
        self.assertEqual(r.fields[ar.F_FINGERPRINT], fp)
        self.assertEqual(r.fields[ar.F_FP_RECORDS], "70")
        self.assertEqual(r.lookups["ad_source"], "fbclid=abc&utm_campaign=MA02-1")

    def test_plain_fields_win_over_payload(self):
        p = ar.sign_ip_payload({"ip": "96.63.217.74", "t": 1, "tz": "Asia/Lagos -60"}, SECRET)
        r = self.ev(rec("72", fr_tz="America/New_York 300", fr_ip_payload=p))
        self.assertNotIn("tz_non_us", r.flags)

    def test_disposable_email_holds(self):
        r = self.ev(rec("40", email="x@mailinator.com"), disposable_domains={"mailinator.com"})
        self.assertEqual(set(r.flags), {"email_disposable"})
        self.assertTrue(r.hold)

    def test_relay_email_is_soft(self):
        r = self.ev(rec("41", email="x@mozmail.com"), disposable_domains=set())
        self.assertEqual(set(r.flags), {"email_relay"})
        self.assertFalse(r.hold)

    def test_proton_is_not_flagged(self):
        r = self.ev(rec("42", email="x@proton.me"), disposable_domains=set())
        self.assertEqual(r.score, 0)

    def test_email_digits_not_scored(self):
        r = self.ev(rec("6", email="jj12345@gmail.com"))
        self.assertEqual(r.score, 0)

    def test_case_1756_name_pattern_alone_is_report_only(self):
        r = self.ev(rec("1756", first="Jacob", last="John", email="jacob.john@outlook.com"))
        self.assertEqual(set(r.flags), {"name_pattern"})
        self.assertEqual(r.score, 1)
        self.assertFalse(r.hold)
        self.assertEqual(r.fields[ar.F_NAME_PATTERN], "1")

    def test_two_soft_flags_hold(self):
        r = self.ev(rec("7", first="Jacob", last="John", otp="2125550100", contact="2125550199"))
        self.assertEqual(set(r.flags), {"name_pattern", "phone_mismatch"})
        self.assertTrue(r.hold)

    def test_unnamed_prior_record_listed_not_scored(self):
        # Same phone entered on an earlier verification page that never reached consent.
        prior = rec("30", otp="2125550100", email="", first="", last="")
        r = self.ev(rec("31", otp="2125550100"), [prior])
        self.assertEqual(r.fields[ar.F_DUP_RECORDS], "30")
        self.assertEqual(r.fields[ar.F_DUP_OTHER_NAME], "0")
        self.assertEqual(r.score, 0)

    def test_named_resubmission_is_soft(self):
        prior = rec("32", first="Ana", last="Rivera")
        r = self.ev(rec("33", first="Ana", last="Rivera"), [prior])
        self.assertEqual(set(r.flags), {"dup_same_name"})
        self.assertFalse(r.hold)

    def test_puerto_rico_counts_as_us(self):
        r = self.ev(rec("34", otp="7875550100", contact="7875550100"))
        self.assertNotIn("phone_non_us", r.flags)

    def test_invalid_number_is_soft(self):
        r = self.ev(rec("35", otp="5550100", contact="5550100"))
        self.assertEqual(set(r.flags), {"phone_invalid"})
        self.assertFalse(r.hold)

    def test_voip_lookup_holds_and_writes_fields(self):
        def lookup(e164):
            return {"line_type": "nonFixedVoip", "carrier": "TextNow", "country": "US", "valid": True}
        r = self.ev(rec("8"), phone_lookup=lookup)
        self.assertIn("phone_voip", r.flags)
        self.assertTrue(r.hold)
        self.assertEqual(r.fields[ar.F_PHONE_LINE_TYPE], "nonFixedVoip")
        self.assertEqual(r.fields[ar.F_PHONE_CARRIER], "TextNow")
        self.assertEqual(r.fields[ar.F_PHONE_COUNTRY], "US")

    def test_fixed_voip_and_mobile_do_not_flag(self):
        for lt in ("fixedVoip", "mobile", "landline"):
            r = self.ev(rec("9"), phone_lookup=lambda e: {"line_type": lt, "country": "US"})
            self.assertNotIn("phone_voip", r.flags, lt)

    def test_lookup_error_is_ignored(self):
        r = self.ev(rec("9"), phone_lookup=lambda e: {"error": "http_429"})
        self.assertEqual(r.score, 0)
        self.assertNotIn(ar.F_PHONE_LINE_TYPE, r.fields)

    def test_contact_phone_checked_separately(self):
        seen = []
        def lookup(e164):
            seen.append(e164)
            return {"line_type": "nonFixedVoip" if e164.endswith("0200") else "mobile", "country": "US"}
        r = self.ev(rec("10", otp="2125550100", contact="2125550200"), phone_lookup=lookup)
        self.assertEqual(seen, ["+12125550100", "+12125550200"])
        self.assertEqual(r.fields[ar.F_PHONE_LINE_TYPE], "mobile")
        self.assertEqual(r.fields[ar.F_CONTACT_LINE_TYPE], "nonFixedVoip")
        self.assertIn("phone_voip", r.flags)
        self.assertIn("contact", r.flags["phone_voip"])

    def test_foreign_number_flags_without_lookup(self):
        r = self.ev(rec("11", otp="+442079460958", contact="+442079460958"))
        self.assertIn("phone_non_us", r.flags)
        self.assertTrue(r.hold)

    def test_ip_payload_vpn_and_country(self):
        p = ar.sign_ip_payload({"ip": "5.6.7.8", "t": 1765300000, "country": "NG", "proxy": True, "type": "VPN"}, SECRET)
        r = self.ev(rec("12", fr_ip_payload=p))
        self.assertIn("ip_non_us", r.flags)
        self.assertIn("ip_proxy", r.flags)
        self.assertEqual(r.fields[ar.F_IP], "5.6.7.8")
        self.assertEqual(r.fields[ar.F_IP_COUNTRY], "NG")
        self.assertEqual(r.fields[ar.F_IP_TYPE], "VPN")

    def test_ip_payload_us_residential_clean(self):
        p = ar.sign_ip_payload({"ip": "96.63.217.74", "t": 1765300000, "country": "US", "proxy": False, "type": "Residential"}, SECRET)
        r = self.ev(rec("13", fr_ip_payload=p))
        self.assertEqual(r.score, 0)
        self.assertEqual(r.fields[ar.F_IP_COUNTRY], "US")

    def test_ip_payload_without_intel_uses_lookup(self):
        p = ar.sign_ip_payload({"ip": "9.9.9.9", "t": 1765300000}, SECRET)
        r = self.ev(rec("14", fr_ip_payload=p), ip_lookup=lambda ip: {"country": "CA", "proxy": False, "type": "Residential"})
        self.assertIn("ip_non_us", r.flags)

    def test_private_ip_in_payload_ignored(self):
        p = ar.sign_ip_payload({"ip": "10.248.88.37", "t": 1765300000, "country": "US"}, SECRET)
        r = self.ev(rec("15", fr_ip_payload=p))
        self.assertNotIn(ar.F_IP, r.fields)

    def test_forged_payload_ignored(self):
        p = ar.sign_ip_payload({"ip": "5.6.7.8", "t": 1765300000, "country": "NG", "proxy": True}, "wrong")
        r = self.ev(rec("16", fr_ip_payload=p))
        self.assertEqual(r.score, 0)

    def test_burst_flag(self):
        roster = [rec(str(i), otp=f"212555{i:04d}", email=f"p{i}@gmail.com", ts=f"2026-12-06 03:{20 + i:02d}:00") for i in range(1, 4)]
        r = self.ev(rec("20", ts="2026-12-06 03:21:00"), roster)
        self.assertIn("burst", r.flags)
        self.assertFalse(r.hold)

    def test_import_rows_shape(self):
        r = self.ev(rec("21"))
        rows = ar.redcap_import_rows("21", r)
        self.assertEqual(rows[0]["record_id"], "21")
        self.assertEqual(rows[0]["redcap_event_name"], ar.SCREENER_EVENT)
        self.assertTrue(all(k.startswith("fr_") or k in ("record_id", "redcap_event_name") for k in rows[0]))


class FakeResp:
    def __init__(self, status, body):
        self.status_code, self._b = status, body
    def json(self):
        return self._b
    def raise_for_status(self):
        if self.status_code >= 400:
            raise RuntimeError(self.status_code)


class Lookups(unittest.TestCase):
    def test_twilio_parsing(self):
        class H:
            def get(self, url, params=None, auth=None, timeout=None):
                assert url.endswith("/v2/PhoneNumbers/+12125550100") and params == {"Fields": "line_type_intelligence"}
                return FakeResp(200, {"country_code": "US", "valid": True,
                                      "line_type_intelligence": {"type": "nonFixedVoip", "carrier_name": "Bandwidth"}})
        out = ar.twilio_line_type("+12125550100", "AC", "tok", http=H())
        self.assertEqual(out, {"line_type": "nonFixedVoip", "carrier": "Bandwidth", "country": "US", "valid": True})

    def test_twilio_unconfigured_and_http_error(self):
        self.assertEqual(ar.twilio_line_type("+12125550100", "", "", http=None)["error"], "not_configured")
        class H:
            def get(self, *a, **k):
                return FakeResp(429, {})
        self.assertEqual(ar.twilio_line_type("+12125550100", "AC", "t", http=H())["error"], "http_429")

    def test_proxycheck_parsing(self):
        class H:
            def get(self, url, params=None, timeout=None):
                assert url.endswith("/v2/5.6.7.8") and params["vpn"] == 1 and params["key"] == "k"
                return FakeResp(200, {"status": "ok", "5.6.7.8": {"proxy": "yes", "type": "VPN", "isocode": "NG", "risk": 73, "provider": "X"}})
        out = ar.proxycheck_ip("5.6.7.8", "k", http=H())
        self.assertEqual(out["country"], "NG")
        self.assertTrue(out["proxy"])
        self.assertEqual(out["type"], "VPN")

    def test_proxycheck_denied(self):
        class H:
            def get(self, *a, **k):
                return FakeResp(200, {"status": "denied", "message": "quota"})
        self.assertEqual(ar.proxycheck_ip("5.6.7.8", "", http=H())["error"], "quota")


class RunReview(unittest.TestCase):
    """Orchestration with a fake REDCap: feature flag off -> nothing; on + dry-run
    -> export calls only; write=True -> one import of fr_* fields."""

    class Cfg:
        REDCAP_API_URL = "https://redcap.test/api/"
        REDCAP_API_TOKEN = "T"
        TWILIO_ACCOUNT_SID = None
        TWILIO_AUTH_TOKEN = None

    class H:
        def __init__(self):
            self.posts = []
        def post(self, url, data=None, timeout=None):
            self.posts.append(data)
            if data.get("content") == "record" and "data" in data:
                return FakeResp(200, {"count": 1})
            if data.get("records[0]") == "1049":
                return FakeResp(200, [rec("1049", otp="3475550100", contact="2125550100", email="b2@gmail.com", first="Beta", last="Two")])
            return FakeResp(200, [rec("1048", otp="3475550100", email="a1@gmail.com", first="Alpha", last="One"),
                                  rec("1049", otp="3475550100", contact="2125550100", email="b2@gmail.com", first="Beta", last="Two")])

    def setUp(self):
        self._env = dict(os.environ)
    def tearDown(self):
        os.environ.clear(); os.environ.update(self._env)

    def test_disabled_does_nothing(self):
        os.environ.pop("APPLICANT_REVIEW_ENABLED", None)
        h = self.H()
        self.assertIsNone(ar.run_review("1049", config=self.Cfg(), http=h))
        self.assertEqual(h.posts, [])

    def test_dry_run_exports_but_never_imports(self):
        os.environ["APPLICANT_REVIEW_ENABLED"] = "true"
        os.environ["APPLICANT_REVIEW_DRY_RUN"] = "true"
        h = self.H()
        r = ar.run_review("1049", config=self.Cfg(), http=h)
        self.assertTrue(r.hold)
        self.assertEqual(len(h.posts), 2)
        self.assertTrue(all("data" not in p for p in h.posts))

    def test_write_imports_once(self):
        os.environ["APPLICANT_REVIEW_ENABLED"] = "true"
        h = self.H()
        r = ar.run_review("1049", config=self.Cfg(), http=h, write=True)
        imports = [p for p in h.posts if "data" in p]
        self.assertEqual(len(imports), 1)
        self.assertEqual(imports[0]["overwriteBehavior"], "normal")
        self.assertIn('"fr_hold": "1"', imports[0]["data"])
        self.assertIn('"record_id": "1049"', imports[0]["data"])


if __name__ == "__main__":
    unittest.main()
