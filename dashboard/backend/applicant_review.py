"""Applicant fraud-review flags for the REDCap screener (PI request 2026-12-09).

NOT WIRED IN. Nothing imports this module from main.py yet, nothing is deployed,
and `run_review` defaults to dry-run. It exists so the logic can be read, tested
and calibrated before anything touches a live record.

What it is for
--------------
Several interview no-shows / fakes (records 1048 + 1049 = one person under two
names, 9 minutes apart on one phone; 1756 = surname that is a first name,
Meta ad, outlook.com) got all the way to a paid interview slot. Staff caught
them by hand. This module computes the signals that would have caught them at
screener time and turns them into REVIEW flags, never into an exclusion:

  hard flags (each alone puts the record on hold)
    phone_voip         verified or contact number is a non-fixed VoIP line
    phone_non_us       verified or contact number is not a US number (US
                       territories such as PR count as US)
    ip_non_us          consent-time IP geolocates outside the US
    ip_proxy           consent-time IP is a VPN / proxy / Tor / hosting address
    dup_other_name     a prior record shares a phone or email under a DIFFERENT name
    email_disposable   e-mail domain is on the disposable-email-domains block list
                       (data/disposable_email_blocklist.conf, CC0; 0 hits on the
                       1,034 historical screener e-mails checked 2026-12-09)
    tz_non_us          browser time zone (hidden field fr_tz) is outside the US
    tz_ip_mismatch     US IP but a non-US browser clock: the classic VPN tell
    fingerprint_other_name  a prior record was filled from the same browser
                       (fr_fingerprint) under a DIFFERENT name

  soft flags (two or more together put the record on hold; one alone is only
  shown in the review report)
    name_pattern       surname is itself a common first name ("Jacob John")
    phone_mismatch     verified OTP phone != contact phone given on the opt-in form
    phone_invalid      a number libphonenumber cannot validate (typo or fake)
    burst              3+ other screeners started within 10 minutes of this one
    dup_same_name      a prior NAMED record shares phone/email under the same
                       name (a resubmission; usually benign, worth a look)
    email_relay        e-mail is an alias/forwarding relay (Firefox Relay, Apple
                       Hide My Email, DuckDuckGo, SimpleLogin, addy.io): a real
                       inbox behind it, but no stable identity
    lang_non_en        browser language is not English
    device_mismatch    user agent (fr_ua) contradicts the declared device: desktop
                       browser, or Android UA with "iPhone" declared / vice versa
    fingerprint_same_name   same browser, same name on a prior record (resubmission)

The browser values (fr_tz, fr_lang, fr_ua, fr_screen, fr_fingerprint) are
written by a script in a descriptive field on the verification survey, see
docs/applicant_review_redcap.md section 3b. They are self-reported by the
browser: good against the careless majority, not proof.

  recorded but not scored
    fr_dup_records also lists prior records that never reached the consent
    page (phone entered, no name): that is the same person starting over.
    E-mail digit count was tried and dropped: 28% of all applicants and 22% of
    enrolled participants have 3+ digits, so it separates nothing.

"Hold" means: the backend writes fr_hold=1 on the record and REDCap's two
invitation alerts carry the extra condition [fr_hold] <> '1', so the applicant
is simply not invited until a coordinator clears the hold. Nothing is deleted,
renamed or marked ineligible by software (retention rule; see memory
feedback_never_delete_data). Staff keep the final say in every case.

Data flow (when integrated)
---------------------------
REDCap Data Entry Trigger (instrument = email_text_optin, the last screener form
that carries contact info) -> run_review(record_id) -> export the record + a
thin roster -> evaluate_record() -> REDCap record import of the fr_* fields.
The consent-time IP arrives separately: a script in a descriptive field on the
verification survey calls GET /api/screener/ip-check (applicant_review_router)
and stores the signed result in the hidden field fr_ip_payload; evaluate_record
verifies the signature before trusting it.

REDCap side (one-time, Online Designer draft mode; the API cannot add fields):
see docs/applicant_review_redcap.md for the exact field list and alert edit.

Third-party calls, all optional and all skipped when unconfigured:
  Twilio Lookup v2 line_type_intelligence  ($0.008 / lookup)
  proxycheck.io                            (free key, 1,000 / day)
"""
from __future__ import annotations

import hashlib
import hmac
import json
import logging
import os
import re
import time
from dataclasses import dataclass, field
from datetime import datetime, timedelta
from typing import Callable, Iterable, Optional

import requests as http_requests

try:  # optional at import time so tests of the pure functions never need it
    import phonenumbers
    from phonenumbers import PhoneNumberType
except ImportError:  # pragma: no cover
    phonenumbers = None
    PhoneNumberType = None

from phone_utils import normalize_phone, to_e164

logger = logging.getLogger(__name__)

# --------------------------------------------------------------------------
# REDCap field names written by this module (all on the consent/screener event).
# Keep in sync with docs/applicant_review_redcap.md.
# --------------------------------------------------------------------------
FIELD_PREFIX = "fr_"
F_IP_PAYLOAD = "fr_ip_payload"          # hidden; filled by the survey-page script
F_IP = "fr_ip"
F_IP_COUNTRY = "fr_ip_country"
F_IP_TYPE = "fr_ip_type"                # Residential / VPN / Hosting / TOR / ...
F_PHONE_LINE_TYPE = "fr_phone_line_type"
F_PHONE_CARRIER = "fr_phone_carrier"
F_PHONE_COUNTRY = "fr_phone_country"
F_CONTACT_LINE_TYPE = "fr_contact_line_type"
F_DUP_RECORDS = "fr_dup_records"        # comma-separated prior record ids
F_DUP_OTHER_NAME = "fr_dup_other_name"  # 1/0
F_NAME_PATTERN = "fr_name_pattern"      # 1/0
F_REASONS = "fr_review_reasons"         # human-readable, one per line
F_SCORE = "fr_review_score"
F_HOLD = "fr_hold"                      # 1 = do not invite until cleared
F_CHECKED_AT = "fr_checked_at"
F_TZ = "fr_tz"                          # hidden; browser IANA zone + UTC offset minutes
F_LANG = "fr_lang"                      # hidden; navigator.language
F_UA = "fr_ua"                          # hidden; user agent (truncated)
F_SCREEN = "fr_screen"                  # hidden; WxHxDPR
F_FINGERPRINT = "fr_fingerprint"        # hidden; sha256 of the above + hw hints
F_TZ_NON_US = "fr_tz_non_us"            # 1/0, written by the backend (REDCap @CALCTEXT can also do it)
F_FP_RECORDS = "fr_fp_records"          # prior record ids with the same fingerprint

SCREENER_EVENT = "consent__screener_arm_1"
TRIGGER_INSTRUMENTS = ("email_text_optin",)   # last screener form with contact info

# Score weights. Hard = 2, soft = 1, hold at >= 2: one hard flag or two soft
# flags holds; one soft flag is report-only.
HARD_FLAGS = {"phone_voip": 2, "phone_non_us": 2, "ip_non_us": 2, "ip_proxy": 2, "dup_other_name": 2,
              "email_disposable": 2, "tz_non_us": 2, "tz_ip_mismatch": 2, "fingerprint_other_name": 2}
SOFT_FLAGS = {"name_pattern": 1, "phone_mismatch": 1, "phone_invalid": 1, "burst": 1, "dup_same_name": 1,
              "email_relay": 1, "lang_non_en": 1, "device_mismatch": 1, "fingerprint_same_name": 1}

# IANA zones used in the US and its territories (exhaustive per tzdata). An
# explicit allow-list: an unknown "America/..." zone is Canada, Mexico or South
# America and counts as non-US.
US_ZONES = frozenset({
    "America/New_York", "America/Detroit", "America/Kentucky/Louisville", "America/Kentucky/Monticello",
    "America/Indiana/Indianapolis", "America/Indiana/Vincennes", "America/Indiana/Winamac", "America/Indiana/Marengo",
    "America/Indiana/Petersburg", "America/Indiana/Vevay", "America/Indiana/Tell_City", "America/Indiana/Knox",
    "America/Indianapolis", "America/Fort_Wayne", "America/Louisville", "America/Chicago", "America/Menominee",
    "America/North_Dakota/Center", "America/North_Dakota/New_Salem", "America/North_Dakota/Beulah", "America/Denver",
    "America/Boise", "America/Phoenix", "America/Shiprock", "America/Los_Angeles", "America/Anchorage", "America/Juneau",
    "America/Sitka", "America/Metlakatla", "America/Yakutat", "America/Nome", "America/Adak", "America/Atka",
    "America/Puerto_Rico", "America/St_Thomas", "America/Virgin", "Pacific/Honolulu", "Pacific/Johnston",
    "Pacific/Guam", "Pacific/Saipan", "Pacific/Pago_Pago", "Pacific/Samoa", "Pacific/Midway", "Pacific/Wake",
    "US/Eastern", "US/Central", "US/Mountain", "US/Pacific", "US/Alaska", "US/Hawaii", "US/Arizona", "US/Aleutian",
    "US/East-Indiana", "US/Indiana-Starke", "US/Michigan", "US/Samoa", "Navajo",
    "EST", "EST5EDT", "CST6CDT", "MST", "MST7MDT", "PST8PDT", "HST",
})

# Alias/forwarding relays. Not disposable (mail reaches a real inbox) and used
# by privacy-minded real people, so soft. Encrypted mailbox providers such as
# Proton or Tuta are ordinary providers and are NOT listed here.
RELAY_DOMAINS = frozenset({"privaterelay.appleid.com", "mozmail.com", "duck.com", "simplelogin.co",
                           "simplelogin.com", "simplelogin.fr", "aleeas.com", "anonaddy.me", "anonaddy.com",
                           "addy.io", "passmail.net", "passmail.com", "passinbox.com", "passfwd.com",
                           "icloud.com.relay", "relay.firefox.com"})
_DISPOSABLE_CACHE: dict = {}
HOLD_THRESHOLD = 2

# US territories share the +1 plan; a PR/VI/GU number is a US resident's number.
US_REGIONS = {"US", "PR", "VI", "GU", "AS", "MP"}
BURST_WINDOW = timedelta(minutes=10)
BURST_MIN_OTHERS = 3

# Twilio line types that count as "VoIP" for the flag. fixedVoip (e.g. Comcast
# home phone, Google Fiber) is a real household line and is NOT flagged.
VOIP_LINE_TYPES = {"nonFixedVoip"}
IP_PROXY_TYPES = {"vpn", "proxy", "tor", "hosting", "socks", "socks4", "socks5", "openvpn", "compromised"}

# Record fields we read (exported on the screener event).
RECORD_FIELDS = (
    "record_id", "otp_phone", "subj_phone", "subj_email",
    "subj_first_name", "subj_last_name", "subj_name_first_last",
    "subj_pref_communication", "source_id", "subj_qualified", "ne_reason",
    "subj_device_type", "device_type",
    F_IP_PAYLOAD, F_TZ, F_LANG, F_UA, F_SCREEN, F_FINGERPRINT,
)
ROSTER_FIELDS = ("record_id", "otp_phone", "subj_phone", "subj_email",
                 "subj_first_name", "subj_last_name", "subj_name_first_last", F_FINGERPRINT, F_IP_PAYLOAD)

# Browser values the landing page may send to /api/screener/ip-check; they ride
# inside the signed payload and are read back here when the plain fr_* hidden
# fields are blank. Keys are short to keep the survey-link prefill URL small.
PAYLOAD_BROWSER_KEYS = {"tz": F_TZ, "lang": F_LANG, "ua": F_UA, "scr": F_SCREEN, "fp": F_FINGERPRINT}
PAYLOAD_MAX_LEN = {"tz": 60, "lang": 20, "ua": 250, "scr": 30, "fp": 64, "src": 120}

# REDCap codes on subj_device_type / device_type: 0 = iOS, 1 = Android.
DEVICE_CODES = {"0": "ios", "1": "android"}

# Common US given names used as the fallback first-name list for the
# name-pattern flag. The production list should be the SSA national names file
# (set APPLICANT_REVIEW_FIRST_NAMES_FILE to a one-name-per-line file); the
# roster's own first names are always unioned in. Lower-case.
SEED_FIRST_NAMES = frozenset("""
aaron abigail adam addison adrian aiden alan albert alex alexander alexandra alexis alice
alicia allison alyssa amanda amber amelia amy andrea andrew angela angel anna anthony
antonio april ariana arthur ashley aubrey audrey austin ava avery bailey barbara
benjamin bentley bethany billy blake bobby bradley brandon brenda brian brianna brittany
brooke brooklyn bruce bryan caleb cameron camila carl carlos carmen carol caroline carter
casey catherine chad charles charlie charlotte chase chelsea cheryl chloe chris christian
christina christine christopher cindy claire clara cody cole colin connor cooper corey
courtney craig crystal cynthia dale dalton daniel danielle danny david dawn dean deborah
debra dennis derek destiny diana diane dominic donald donna dorothy douglas dustin dylan
easton edward elaine eleanor elena eli elijah elizabeth ella ellie emily emma eric erica
erin ethan eugene eva evan evelyn everett faith felix fiona frances francis frank gabriel
gabriella gary gavin genesis george gerald gianna glenn grace grant gregory hailey hannah
harold harper harrison harry hayden heather helen henry holly howard hudson hunter ian
isaac isabel isabella isaiah ivan jack jackson jacob jade jaden jaime james jamie jane
janet jared jasmine jason jasper jay jayden jean jeffrey jenna jennifer jeremy jerry jesse
jessica jill jimmy joan joe joel john johnny jonathan jordan jose joseph joshua joyce juan
judith judy julia julian julie justin kaitlyn karen katelyn katherine kathleen kathryn
kathy katie kayla keith kelly kelsey kendall kenneth kevin kimberly kyle kylie landon larry
laura lauren lawrence layla leah lee leo leon leonard leslie levi liam lillian lily lincoln
linda lindsey lisa logan lori louis lucas lucy luis luke lydia lynn mackenzie madeline
madison makayla malik marcus margaret maria mariah marie marilyn mario marissa mark martha
martin mary mason matthew maya megan melanie melissa mia micah michael michelle miguel
miles molly morgan nancy naomi natalie nathan nathaniel neil nicholas nicole noah nolan
nora norman oliver olivia omar oscar owen paige pamela patricia patrick paul paula payton
peter peyton philip phillip phoebe preston quinn rachel ralph randy raymond rebecca reese
regina riley robert roger ronald rose roy ruby russell ruth ryan sadie sam samantha samuel
sandra sara sarah savannah scarlett scott sean sebastian seth shane shannon sharon shawn
shelby sierra skylar sofia sophia sophie spencer stacy stanley stella stephanie stephen
steven summer susan sydney tanner taylor teresa terry theodore theresa thomas tiffany
timothy todd travis trevor tristan tyler valerie vanessa victor victoria vincent violet
virginia walter wayne wesley william willie wyatt xavier zachary zoe zoey
""".split())

# Surnames that are also first names but so common as surnames that flagging
# them would mostly hit real people. Still soft, but we leave these out.
NAME_PATTERN_EXEMPT = frozenset({"james", "thomas", "martin", "lee", "scott", "morgan", "taylor",
                                 "allen", "jordan", "henry", "howard", "wallace", "grant", "carter",
                                 "ryan", "murphy", "kelly", "russell", "mason", "parker", "cooper",
                                 "hunter", "harrison", "jackson", "austin", "wayne", "francis"})


# --------------------------------------------------------------------------
# Pure helpers
# --------------------------------------------------------------------------
def canonical_email(raw) -> str:
    """Lower-case; drop +tags; for gmail also drop dots (gmail ignores them).
    '' when there is no usable address."""
    e = (raw or "").strip().lower()
    if "@" not in e:
        return ""
    local, dom = e.rsplit("@", 1)
    local = local.split("+", 1)[0]
    if dom in ("gmail.com", "googlemail.com"):
        local = local.replace(".", "")
        dom = "gmail.com"
    return f"{local}@{dom}" if local else ""


def email_domain(raw) -> str:
    e = (raw or "").strip().lower()
    return e.rsplit("@", 1)[1] if "@" in e else ""


def load_disposable_domains(path: Optional[str] = None) -> frozenset:
    """Block list from disposable-email-domains (one domain per line, '#'
    comments). Cached per path. Missing file -> empty set (flag never fires)."""
    path = path or os.getenv("APPLICANT_REVIEW_DISPOSABLE_FILE") or os.path.join(
        os.path.dirname(os.path.abspath(__file__)), "data", "disposable_email_blocklist.conf")
    if path not in _DISPOSABLE_CACHE:
        doms = set()
        try:
            with open(path, encoding="utf-8") as fh:
                for line in fh:
                    d = line.strip().lower()
                    if d and not d.startswith("#"):
                        doms.add(d)
        except OSError:
            logger.warning(f"[ApplicantReview] disposable-domain list not found at {path}")
        _DISPOSABLE_CACHE[path] = frozenset(doms)
    return _DISPOSABLE_CACHE[path]


def disposable_domain_match(domain: str, block: Iterable[str]) -> Optional[str]:
    """The listed domain that covers `domain` (exact or a parent domain, since
    throwaway services hand out sub-domains), else None."""
    block = block if isinstance(block, (set, frozenset)) else set(block)
    parts = (domain or "").lower().split(".")
    for i in range(max(len(parts) - 1, 0)):
        cand = ".".join(parts[i:])
        if cand in block:
            return cand
    return None


def tz_is_us(tz_value) -> Optional[bool]:
    """fr_tz holds 'Area/City <offsetMinutes>'. True/False, or None when blank
    or unparseable (an old browser without Intl). UTC/Etc zones count as
    unknown, not foreign."""
    # Accept "Area/City 300", "Area/City|300", "Area/City,300" or a bare zone.
    m = re.match(r"\s*([A-Za-z_+\-]+(?:/[A-Za-z0-9_+\-]+)*)", tz_value or "")
    zone = m.group(1) if m else ""
    if not zone or zone.startswith(("Etc/", "UTC", "GMT")) or zone in ("Zulu", "Universal"):
        return None
    if "/" not in zone and zone not in US_ZONES:
        return None  # bare abbreviations we do not know: unknown, not foreign
    return zone in US_ZONES


def lang_is_english(lang_value) -> Optional[bool]:
    v = (lang_value or "").strip().lower()
    if not v:
        return None
    return v.split("-")[0].split("_")[0] == "en"


def ua_platform(ua) -> Optional[str]:
    """'ios' | 'android' | 'desktop' | None from a user agent string."""
    u = (ua or "").lower()
    if not u:
        return None
    if "iphone" in u or "ipad" in u or "ipod" in u:
        return "ios"
    if "android" in u:
        return "android"
    if any(k in u for k in ("windows nt", "macintosh", "x11", "cros", "linux x86")):
        return "desktop"
    return None


def device_mismatch(ua, declared_code) -> Optional[str]:
    """Reason when the browser contradicts the declared device; None otherwise.
    A desktop browser is not by itself fraud (someone may screen on a laptop),
    so it is one soft flag; an Android UA declaring iPhone is the same weight."""
    plat = ua_platform(ua)
    declared = DEVICE_CODES.get(str(declared_code or "").strip())
    if not plat or not declared:
        return None
    if plat == "desktop":
        return f"device_mismatch: screener filled from a desktop browser while declaring {declared}"
    if plat != declared:
        return f"device_mismatch: browser is {plat} but declared device is {declared}"
    return None


def record_fingerprint(record: dict, secret: Optional[str] = None) -> str:
    """Fingerprint from the plain hidden field, else from the signed payload
    (landing-page capture). '' when absent or shorter than 32 hex chars."""
    fp = (record.get(F_FINGERPRINT) or "").strip().lower()
    if len(fp) < 32:
        payload = verify_ip_payload(record.get(F_IP_PAYLOAD), secret=secret, max_age_hours=None) or {}
        fp = str(payload.get("fp") or "").strip().lower()
    return fp if len(fp) >= 32 else ""


def find_fingerprint_matches(record: dict, roster: Iterable[dict], secret: Optional[str] = None) -> list:
    """Prior records with the same browser fingerprint (non-empty, >= 32 chars),
    read from fr_fingerprint or from the signed payload. Same shape as find_duplicates()."""
    fp = record_fingerprint(record, secret)
    if not fp:
        return []
    me = record.get("record_id")
    my_name = normalize_name(record.get("subj_first_name"), record.get("subj_last_name"), record.get("subj_name_first_last"))
    out = []
    for r in roster:
        if r.get("record_id") == me or record_fingerprint(r, secret) != fp:
            continue
        their_name = normalize_name(r.get("subj_first_name"), r.get("subj_last_name"), r.get("subj_name_first_last"))
        other = bool(my_name) and bool(their_name) and my_name != their_name
        out.append({"record_id": r.get("record_id"), "matched_on": ["fingerprint"],
                    "same_name": not other, "unnamed": not their_name})
    return out


def email_digit_count(raw) -> int:
    e = (raw or "").strip().lower()
    if "@" not in e:
        return 0
    return sum(c.isdigit() for c in e.rsplit("@", 1)[0])


def _name_tokens(s) -> list:
    return [t for t in re.split(r"[^a-z]+", (s or "").strip().lower()) if t]


def normalize_name(first, last, combined=None) -> str:
    """'first last' lower-cased, single-spaced, punctuation stripped.
    Falls back to the combined field when the parts are blank."""
    toks = _name_tokens(first) + _name_tokens(last)
    if not toks:
        toks = _name_tokens(combined)
    return " ".join(toks)


def name_pattern_flag(first, last, first_names: Iterable[str]) -> Optional[str]:
    """Return a reason string when the surname looks like a given name
    ("Jacob John", "Daniel Samuel"), else None. Soft signal: real people have
    these names, which is why it only feeds the review bucket.

    Rules: every token of the last name is in `first_names` and none is in
    NAME_PATTERN_EXEMPT; a last name that equals the first name also flags."""
    names = {n.lower() for n in first_names}
    last_toks = _name_tokens(last)
    first_toks = _name_tokens(first)
    if not last_toks or not first_toks:
        return None
    if last_toks == first_toks:
        return "name_pattern: last name repeats the first name"
    if all(t in names and t not in NAME_PATTERN_EXEMPT for t in last_toks):
        return f"name_pattern: surname '{last_toks[-1]}' is a common first name"
    return None


def build_first_names(roster: Iterable[dict], extra_file: Optional[str] = None,
                      min_roster_count: int = 2) -> set:
    """Seed list ∪ optional file (SSA list, one name per line) ∪ roster first
    names that appear on >= `min_roster_count` records (a token that shows up as
    a given name twice in our own applicants is a given name)."""
    names = set(SEED_FIRST_NAMES)
    path = extra_file or os.getenv("APPLICANT_REVIEW_FIRST_NAMES_FILE")
    if path and os.path.exists(path):
        with open(path, encoding="utf-8") as fh:
            for line in fh:
                tok = line.strip().split(",")[0].strip().lower()
                if tok.isalpha():
                    names.add(tok)
    counts: dict = {}
    for r in roster:
        toks = _name_tokens(r.get("subj_first_name"))
        if toks:
            counts[toks[0]] = counts.get(toks[0], 0) + 1
    names.update(t for t, n in counts.items() if n >= min_roster_count and len(t) > 2)
    return names


def phone_basic(raw) -> dict:
    """libphonenumber view of a number: {'e164', 'valid', 'region', 'type'}.
    US numbers come back as FIXED_LINE_OR_MOBILE, never VOIP, so this only
    settles validity and country; line type needs the carrier lookup."""
    out = {"e164": to_e164(raw), "valid": None, "region": None, "type": None}
    if not out["e164"] or phonenumbers is None:
        return out
    try:
        num = phonenumbers.parse(out["e164"], None)
        out["valid"] = phonenumbers.is_valid_number(num)
        out["region"] = phonenumbers.region_code_for_number(num)
        out["type"] = PhoneNumberType.to_string(phonenumbers.number_type(num)) \
            if hasattr(PhoneNumberType, "to_string") else str(phonenumbers.number_type(num))
    except Exception as e:  # unparseable
        out["error"] = type(e).__name__
    return out


def _parse_ts(s) -> Optional[datetime]:
    for fmt in ("%Y-%m-%d %H:%M:%S", "%Y-%m-%d %H:%M"):
        try:
            return datetime.strptime((s or "")[:19], fmt)
        except Exception:
            continue
    return None


def find_duplicates(record: dict, roster: Iterable[dict]) -> list:
    """Prior records sharing a phone (OTP or contact) or canonical e-mail with
    `record`. Returns [{'record_id', 'matched_on': [...], 'same_name': bool}],
    oldest first. The record itself (by id) is skipped."""
    me = record.get("record_id")
    my_phones = {p for p in (normalize_phone(record.get("otp_phone")), normalize_phone(record.get("subj_phone"))) if p}
    my_email = canonical_email(record.get("subj_email"))
    my_name = normalize_name(record.get("subj_first_name"), record.get("subj_last_name"), record.get("subj_name_first_last"))
    out = []
    for r in roster:
        if r.get("record_id") == me:
            continue
        matched = []
        their_phones = {p for p in (normalize_phone(r.get("otp_phone")), normalize_phone(r.get("subj_phone"))) if p}
        if my_phones & their_phones:
            matched.append("phone")
        if my_email and canonical_email(r.get("subj_email")) == my_email:
            matched.append("email")
        if matched:
            their_name = normalize_name(r.get("subj_first_name"), r.get("subj_last_name"), r.get("subj_name_first_last"))
            # A prior record with NO name is an abandoned verification page
            # (phone entered, consent never reached): the same person starting
            # over, not a second identity. Only two different NON-EMPTY names
            # make an "other name" match.
            other = bool(my_name) and bool(their_name) and my_name != their_name
            out.append({"record_id": r.get("record_id"), "matched_on": matched,
                        "same_name": not other, "unnamed": not their_name})
    return out


def burst_size(record: dict, roster: Iterable[dict], ts_field: str = "verification_timestamp") -> int:
    """How many OTHER records started their screener within BURST_WINDOW of this one."""
    t0 = _parse_ts(record.get(ts_field))
    if not t0:
        return 0
    n = 0
    for r in roster:
        if r.get("record_id") == record.get("record_id"):
            continue
        t = _parse_ts(r.get(ts_field))
        if t and abs(t - t0) <= BURST_WINDOW:
            n += 1
    return n


# --------------------------------------------------------------------------
# Signed IP payload (survey page -> hidden field -> here)
# --------------------------------------------------------------------------
def _ip_secret() -> str:
    return os.getenv("APPLICANT_REVIEW_IP_SECRET", "")


def sign_ip_payload(data: dict, secret: Optional[str] = None) -> str:
    """Compact 'base64url(json).hexhmac' string that fits a REDCap text field."""
    import base64
    body = json.dumps(data, separators=(",", ":"), sort_keys=True).encode()
    key = (secret if secret is not None else _ip_secret()).encode()
    mac = hmac.new(key, body, hashlib.sha256).hexdigest()[:32]
    return base64.urlsafe_b64encode(body).decode().rstrip("=") + "." + mac


def verify_ip_payload(value, secret: Optional[str] = None, max_age_hours: Optional[int] = 72) -> Optional[dict]:
    """Decode a signed payload; None when missing, tampered or (when
    `max_age_hours` is set) too old. The record review passes None: a record
    may be re-reviewed weeks after consent and the HMAC already guarantees the
    payload is ours."""
    import base64
    if not value or "." not in str(value):
        return None
    b64, mac = str(value).rsplit(".", 1)
    try:
        body = base64.urlsafe_b64decode(b64 + "=" * (-len(b64) % 4))
    except Exception:
        return None
    key = (secret if secret is not None else _ip_secret()).encode()
    if not hmac.compare_digest(hmac.new(key, body, hashlib.sha256).hexdigest()[:32], mac):
        return None
    try:
        data = json.loads(body)
    except Exception:
        return None
    issued = data.get("t")
    if max_age_hours is not None and isinstance(issued, (int, float)) and time.time() - issued > max_age_hours * 3600:
        return None
    return data


# --------------------------------------------------------------------------
# Third-party lookups (injectable `http` for tests; all failures return a dict
# with an 'error' key and never raise)
# --------------------------------------------------------------------------
def twilio_line_type(e164: str, account_sid: str, auth_token: str, http=http_requests, timeout: int = 10) -> dict:
    """Twilio Lookup v2 with the line_type_intelligence package.
    -> {'line_type': 'mobile'|'landline'|'fixedVoip'|'nonFixedVoip'|..., 'carrier', 'country', 'valid'}"""
    if not e164 or not account_sid or not auth_token:
        return {"error": "not_configured"}
    try:
        r = http.get(f"https://lookups.twilio.com/v2/PhoneNumbers/{e164}",
                     params={"Fields": "line_type_intelligence"},
                     auth=(account_sid, auth_token), timeout=timeout)
        if r.status_code != 200:
            return {"error": f"http_{r.status_code}"}
        j = r.json()
        lti = j.get("line_type_intelligence") or {}
        return {"line_type": lti.get("type"), "carrier": lti.get("carrier_name"),
                "country": j.get("country_code"), "valid": j.get("valid")}
    except Exception as e:
        return {"error": type(e).__name__}


def proxycheck_ip(ip: str, api_key: str, http=http_requests, timeout: int = 8) -> dict:
    """proxycheck.io v2 -> {'country', 'proxy': bool, 'type', 'risk'}.
    `asn=1` adds country/isocode; `vpn=1` enables VPN detection; `risk=1` the score."""
    if not ip:
        return {"error": "no_ip"}
    try:
        params = {"vpn": 1, "asn": 1, "risk": 1}
        if api_key:
            params["key"] = api_key
        r = http.get(f"https://proxycheck.io/v2/{ip}", params=params, timeout=timeout)
        if r.status_code != 200:
            return {"error": f"http_{r.status_code}"}
        j = r.json()
        if j.get("status") not in ("ok", "warning"):
            return {"error": j.get("message") or j.get("status") or "bad_status"}
        d = j.get(ip) or {}
        return {"country": d.get("isocode") or d.get("country"), "proxy": str(d.get("proxy", "no")).lower() == "yes",
                "type": d.get("type"), "risk": d.get("risk"), "provider": d.get("provider")}
    except Exception as e:
        return {"error": type(e).__name__}


def is_private_ip(ip: str) -> bool:
    """RFC1918 / loopback / link-local. A private address in the consent
    archive means a proxy, not an applicant (seen 2026-12-09: 10.248.88.37)."""
    import ipaddress
    try:
        a = ipaddress.ip_address(ip)
    except Exception:
        return False
    return a.is_private or a.is_loopback or a.is_link_local or a.is_reserved


# --------------------------------------------------------------------------
# Evaluation
# --------------------------------------------------------------------------
@dataclass
class ReviewResult:
    record_id: str
    flags: dict = field(default_factory=dict)      # flag -> reason text
    score: int = 0
    hold: bool = False
    fields: dict = field(default_factory=dict)     # fr_* values to import
    lookups: dict = field(default_factory=dict)    # raw lookup results (for logs)

    def summary(self) -> str:
        return f"record {self.record_id}: score={self.score} hold={int(self.hold)} flags={sorted(self.flags)}"


def _score(flags: dict) -> tuple:
    score = sum(HARD_FLAGS.get(f, SOFT_FLAGS.get(f, 0)) for f in flags)
    return score, score >= HOLD_THRESHOLD


def evaluate_record(record: dict, roster: Iterable[dict], *, first_names: Iterable[str],
                    phone_lookup: Optional[Callable[[str], dict]] = None,
                    ip_lookup: Optional[Callable[[str], dict]] = None,
                    ip_secret: Optional[str] = None,
                    disposable_domains: Optional[Iterable[str]] = None,
                    now: Optional[datetime] = None) -> ReviewResult:
    """Pure-ish: all I/O comes through the injected lookups. `roster` is every
    other screener record (thin dicts with ROSTER_FIELDS + verification_timestamp)."""
    roster = list(roster)
    rid = str(record.get("record_id") or "")
    res = ReviewResult(record_id=rid)
    flags = res.flags
    fields = res.fields

    # --- phones -------------------------------------------------------------
    otp = normalize_phone(record.get("otp_phone"))
    contact = normalize_phone(record.get("subj_phone"))
    if otp and contact and otp != contact:
        flags["phone_mismatch"] = "phone_mismatch: verified (OTP) number differs from contact number"

    def _phone_checks(label: str, raw, lt_field: str, write_carrier: bool):
        # Parse the RAW value: normalize_phone() strips a foreign "+44…" down to
        # digits that then look like a malformed US number.
        if not normalize_phone(raw):
            return
        basic = phone_basic(raw)
        res.lookups[f"{label}_basic"] = basic
        if basic.get("valid") is False:
            flags.setdefault("phone_invalid", f"phone_invalid: {label} number is not a valid phone number")
        elif basic.get("region") and basic["region"] not in US_REGIONS:
            flags["phone_non_us"] = f"phone_non_us: {label} number is a {basic['region']} number"
        if phone_lookup:
            lt = phone_lookup(basic["e164"]) or {}
            res.lookups[f"{label}_lookup"] = lt
            if not lt.get("error"):
                if lt.get("line_type"):
                    fields[lt_field] = lt["line_type"]
                if write_carrier:
                    if lt.get("carrier"):
                        fields[F_PHONE_CARRIER] = str(lt["carrier"])[:100]
                    if lt.get("country"):
                        fields[F_PHONE_COUNTRY] = lt["country"]
                if lt.get("line_type") in VOIP_LINE_TYPES:
                    flags["phone_voip"] = f"phone_voip: {label} number is a non-fixed VoIP line ({lt.get('carrier') or 'unknown carrier'})"
                if lt.get("country") and lt["country"] not in US_REGIONS:
                    flags["phone_non_us"] = f"phone_non_us: {label} number is registered in {lt['country']}"

    _phone_checks("verified", record.get("otp_phone"), F_PHONE_LINE_TYPE, True)
    if contact and contact != otp:
        _phone_checks("contact", record.get("subj_phone"), F_CONTACT_LINE_TYPE, False)

    # --- IP + browser values (signed payload from the survey or landing page) --
    payload = verify_ip_payload(record.get(F_IP_PAYLOAD), secret=ip_secret, max_age_hours=None)
    if payload:
        # Landing-page capture: the payload carries tz/lang/ua/scr/fp. Copy them
        # into the plain fields when those are blank so one code path follows.
        record = dict(record)
        for key, fname in PAYLOAD_BROWSER_KEYS.items():
            if payload.get(key) and not (record.get(fname) or "").strip():
                record[fname] = str(payload[key])
                fields[fname] = str(payload[key])[:PAYLOAD_MAX_LEN[key]]
        if payload.get("src"):
            res.lookups["ad_source"] = payload["src"]
        ip = payload.get("ip") or ""
        res.lookups["ip_payload"] = payload
        if ip and not is_private_ip(ip):
            fields[F_IP] = ip
            intel = payload if "proxy" in payload else (ip_lookup(ip) if ip_lookup else {})
            res.lookups["ip_intel"] = intel
            if not intel.get("error"):
                if intel.get("country"):
                    fields[F_IP_COUNTRY] = intel["country"]
                    if intel["country"] != "US":
                        flags["ip_non_us"] = f"ip_non_us: consent IP geolocates to {intel['country']}"
                if intel.get("type"):
                    fields[F_IP_TYPE] = str(intel["type"])[:40]
                if intel.get("proxy") or str(intel.get("type") or "").lower() in IP_PROXY_TYPES:
                    flags["ip_proxy"] = f"ip_proxy: consent IP is a {intel.get('type') or 'proxy'} address"

    # --- browser signals (hidden survey fields) -----------------------------
    tz_us = tz_is_us(record.get(F_TZ))
    if tz_us is not None:
        fields[F_TZ_NON_US] = "0" if tz_us else "1"
        zone = re.split(r"[\s|,]", (record.get(F_TZ) or "").strip(), 1)[0]
        if not tz_us:
            flags["tz_non_us"] = f"tz_non_us: browser clock is set to {zone}"
        ip_country = fields.get(F_IP_COUNTRY)
        if tz_us is False and ip_country in US_REGIONS:
            flags["tz_ip_mismatch"] = f"tz_ip_mismatch: US IP ({ip_country}) but browser clock set to {zone}"
    if lang_is_english(record.get(F_LANG)) is False:
        flags["lang_non_en"] = f"lang_non_en: browser language is {str(record.get(F_LANG)).strip()[:20]}"
    dm = device_mismatch(record.get(F_UA), record.get("subj_device_type") or record.get("device_type"))
    if dm:
        flags["device_mismatch"] = dm
    fps = find_fingerprint_matches(record, roster, secret=ip_secret)
    if fps:
        fields[F_FP_RECORDS] = ",".join(str(d["record_id"]) for d in fps)[:200]
        other = [d for d in fps if not d["same_name"]]
        named_same = [d for d in fps if d["same_name"] and not d.get("unnamed")]
        if other:
            flags["fingerprint_other_name"] = ("fingerprint_other_name: same browser as record(s) "
                                               + ", ".join(str(d["record_id"]) for d in other) + " under a different name")
        elif named_same:
            flags["fingerprint_same_name"] = ("fingerprint_same_name: same browser and name as record(s) "
                                              + ", ".join(str(d["record_id"]) for d in named_same))

    # --- duplicates ---------------------------------------------------------
    dups = find_duplicates(record, roster)
    fields[F_DUP_OTHER_NAME] = "0"
    if dups:
        fields[F_DUP_RECORDS] = ",".join(str(d["record_id"]) for d in dups)[:200]
        other = [d for d in dups if not d["same_name"]]
        named_same = [d for d in dups if d["same_name"] and not d.get("unnamed")]
        if other:
            fields[F_DUP_OTHER_NAME] = "1"
            flags["dup_other_name"] = ("dup_other_name: shares " + "/".join(sorted({m for d in other for m in d['matched_on']}))
                                       + " with record(s) " + ", ".join(str(d['record_id']) for d in other) + " under a different name")
        elif named_same:
            flags["dup_same_name"] = "dup_same_name: same person appears on record(s) " + ", ".join(str(d['record_id']) for d in named_same)
        # unnamed-only matches (abandoned phone page) are listed in fr_dup_records, not scored

    # --- name pattern -------------------------------------------------------
    first, last = record.get("subj_first_name"), record.get("subj_last_name")
    if not (first or last) and record.get("subj_name_first_last"):
        toks = _name_tokens(record.get("subj_name_first_last"))
        first, last = (toks[0], " ".join(toks[1:])) if len(toks) > 1 else (None, None)
    reason = name_pattern_flag(first, last, first_names)
    fields[F_NAME_PATTERN] = "1" if reason else "0"
    if reason:
        flags["name_pattern"] = reason

    # --- e-mail domain ------------------------------------------------------
    dom = email_domain(record.get("subj_email"))
    if dom:
        block = disposable_domains if disposable_domains is not None else load_disposable_domains()
        hit = disposable_domain_match(dom, block)
        if hit:
            flags["email_disposable"] = f"email_disposable: e-mail domain {dom} is a disposable/temporary mail service ({hit})"
        elif disposable_domain_match(dom, RELAY_DOMAINS):
            flags["email_relay"] = f"email_relay: e-mail domain {dom} is an alias/forwarding relay"

    # --- burst --------------------------------------------------------------
    n = burst_size(record, roster)
    if n >= BURST_MIN_OTHERS:
        flags["burst"] = f"burst: {n} other screeners started within 10 minutes"

    # --- score --------------------------------------------------------------
    res.score, res.hold = _score(flags)
    fields[F_SCORE] = str(res.score)
    fields[F_HOLD] = "1" if res.hold else "0"
    fields[F_REASONS] = "\n".join(flags[k] for k in sorted(flags))[:2000]
    fields[F_CHECKED_AT] = (now or datetime.utcnow()).strftime("%Y-%m-%d %H:%M:%S")
    return res


def redcap_import_rows(record_id: str, result: ReviewResult, event_name: str = SCREENER_EVENT) -> list:
    row = {"record_id": record_id, "redcap_event_name": event_name}
    row.update(result.fields)
    return [row]


# --------------------------------------------------------------------------
# Orchestration (REDCap I/O). Dry-run by default; the feature flag gates it.
# --------------------------------------------------------------------------
def enabled() -> bool:
    return os.getenv("APPLICANT_REVIEW_ENABLED", "false").lower() in ("1", "true", "yes")


def dry_run() -> bool:
    return os.getenv("APPLICANT_REVIEW_DRY_RUN", "true").lower() in ("1", "true", "yes")


def _redcap(config, http, **data):
    data.update(token=config.REDCAP_API_TOKEN, format="json", returnFormat="json")
    r = http.post(config.REDCAP_API_URL, data=data, timeout=120)
    r.raise_for_status()
    return r.json()


def fetch_record(config, record_id: str, http=http_requests) -> Optional[dict]:
    params = {f"fields[{i}]": f for i, f in enumerate(RECORD_FIELDS)}
    rows = _redcap(config, http, content="record", type="flat", exportSurveyFields="true",
                   **{"records[0]": record_id, "events[0]": SCREENER_EVENT}, **params)
    for r in rows:
        if r.get("record_id") == record_id and not r.get("redcap_repeat_instrument"):
            return r
    return rows[0] if rows else None


def fetch_roster(config, http=http_requests) -> list:
    params = {f"fields[{i}]": f for i, f in enumerate(ROSTER_FIELDS)}
    rows = _redcap(config, http, content="record", type="flat", exportSurveyFields="true",
                   **{"events[0]": SCREENER_EVENT}, **params)
    return [r for r in rows if not r.get("redcap_repeat_instrument")]


def write_fields(config, record_id: str, result: ReviewResult, http=http_requests) -> int:
    """Import the fr_* values. overwriteBehavior=normal never blanks a field."""
    rows = redcap_import_rows(record_id, result)
    out = _redcap(config, http, content="record", type="flat", overwriteBehavior="normal",
                  data=json.dumps(rows), returnContent="count")
    return int(out.get("count", 0)) if isinstance(out, dict) else 0


def run_review(record_id: str, *, config, http=http_requests, log=logger,
               write: Optional[bool] = None) -> Optional[ReviewResult]:
    """Full pass for one screener record. Returns the result, or None when the
    feature is off / the record is missing. Writes to REDCap only when
    `write` is True (or, if None, when the DRY_RUN env flag is off)."""
    if not enabled():
        return None
    if not (config.REDCAP_API_URL and config.REDCAP_API_TOKEN):
        log.warning("[ApplicantReview] REDCap API not configured")
        return None
    record = fetch_record(config, record_id, http=http)
    if not record:
        log.info(f"[ApplicantReview] record {record_id} not found on {SCREENER_EVENT}")
        return None
    roster = fetch_roster(config, http=http)

    sid, tok = getattr(config, "TWILIO_ACCOUNT_SID", None), getattr(config, "TWILIO_AUTH_TOKEN", None)
    phone_lookup = (lambda e164: twilio_line_type(e164, sid, tok, http=http)) if (sid and tok) else None
    pc_key = os.getenv("PROXYCHECK_API_KEY", "")
    ip_lookup = lambda ip: proxycheck_ip(ip, pc_key, http=http)  # noqa: E731

    result = evaluate_record(record, roster, first_names=build_first_names(roster),
                             phone_lookup=phone_lookup, ip_lookup=ip_lookup)
    do_write = (not dry_run()) if write is None else write
    log.info(f"[ApplicantReview] {'WRITE' if do_write else 'DRY-RUN'} {result.summary()}")
    if do_write:
        write_fields(config, record_id, result, http=http)
    return result
