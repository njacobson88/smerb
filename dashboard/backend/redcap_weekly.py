"""REDCap weekly-survey completion + automated-reminder status.

Two things study staff need that live in REDCap rather than Firestore:

1. **Weekly survey completion.** `weekly_survey_arm_1` is a repeating event; each
   repeat instance is one week's battery of 10 questionnaires followed by a
   resources page. REDCap stamps a `<instrument>_timestamp` per survey and a
   `<instrument>_complete` status (0 = incomplete, 1 = unverified,
   2 = complete). There is no single "weekly survey done" field, so completion
   is derived from those: the survey is complete once every questionnaire is
   submitted. The resources page is informational and participants routinely
   close it without pressing Submit (2026-11-02: two participants wrote in
   because their weekly report called a finished survey "not finished"), so
   it does not count against them.
2. **Reminders.** The `reminders` instrument (event `reminders_arm_1`) is the
   switchboard Justine set up to gate REDCap's automated survey invitations —
   one radio per contact type, `1 = Send` / `0 = Cancel`.

Everything here is pure except `fetch_*`, so the derivations are unit-testable
without touching the live project.
"""

import html
import logging
import os
import re
import time
from datetime import datetime, timedelta
from typing import Any, Dict, List, Optional

import requests as http_requests

import config

logger = logging.getLogger(__name__)

# ---------------------------------------------------------------------------
# Weekly survey
# ---------------------------------------------------------------------------

WEEKLY_SURVEY_EVENT = "weekly_survey_arm_1"

# Order matters: this is the order REDCap serves them. `wkly_resources` is the
# resource page shown after the last measure (SWLS); it is not a questionnaire.
WEEKLY_SURVEY_INSTRUMENTS = (
    "phq_9",
    "gad_7",
    "social_media_use_measure",
    "cssrs_weekly",
    "bas_2",
    "weight_questionnaire",
    "weekly_alcohol_and_drug_followback",
    "ucla_loneliness_scale10",
    "life_events",
    "swls",
    "wkly_resources",
)
WEEKLY_SURVEY_RESOURCES_PAGE = WEEKLY_SURVEY_INSTRUMENTS[-1]
# The sections a participant actually has to answer; completion is judged on these.
WEEKLY_SURVEY_QUESTIONNAIRES = WEEKLY_SURVEY_INSTRUMENTS[:-1]

REDCAP_STATUS_COMPLETE = "2"

# REDCap stamps survey timestamps in the server's local time, not UTC.
REDCAP_TIMEZONE = "America/New_York"

# The weekly battery is RELEASED by a REDCap alert on Thursday 08:00 (REDCap
# server time) and EXPIRES 48 hours later, Saturday 08:00. "Completed this
# week" therefore means completed inside that open window, not "in the last
# 7 days": with a rolling week, someone who finished on Saturday morning was
# told the following Thursday that they had already done this week's survey
# (staff report 2026-12-11; PI: use the 48 hours it is open). Override via env
# if the coordinator shifts the schedule.
WEEKLY_SURVEY_OPEN_WEEKDAY = int(os.getenv("WEEKLY_SURVEY_OPEN_WEEKDAY", "3"))   # Monday=0 … Thursday=3
WEEKLY_SURVEY_OPEN_HOUR = int(os.getenv("WEEKLY_SURVEY_OPEN_HOUR", "8"))         # REDCap-local hour
WEEKLY_SURVEY_OPEN_HOURS = int(os.getenv("WEEKLY_SURVEY_OPEN_HOURS", "48"))      # how long it stays open

_REDCAP_TS_FORMATS = ("%Y-%m-%d %H:%M:%S", "%Y-%m-%d %H:%M")


def _utc_offset(naive_local: datetime) -> timedelta:
    """Offset to add to a REDCap-local timestamp to get UTC."""
    try:
        from zoneinfo import ZoneInfo

        tz = ZoneInfo(REDCAP_TIMEZONE)
        return -naive_local.replace(tzinfo=tz).utcoffset()
    except Exception:
        # No tzdata available: fall back to Eastern Standard Time. Worst case
        # this is an hour off, which never changes a 7-day window verdict.
        return timedelta(hours=5)


def _redcap_local_now(now_utc: datetime) -> datetime:
    """Naive REDCap-local wall clock for a naive UTC instant."""
    try:
        from zoneinfo import ZoneInfo
        from datetime import timezone

        return now_utc.replace(tzinfo=timezone.utc).astimezone(ZoneInfo(REDCAP_TIMEZONE)).replace(tzinfo=None)
    except Exception:
        return now_utc - timedelta(hours=5)


def current_survey_window(now: Optional[datetime] = None) -> Dict[str, Any]:
    """The most recent release window of the weekly battery, as naive UTC.

    Returns {"opensAt", "closesAt", "isOpen"}: the latest Thursday 08:00
    REDCap-local at or before `now`, and 48 hours after it. Between Saturday
    08:00 and the next Thursday 08:00 the window is the one that just closed,
    which is what a weekend/Monday summary should describe.
    """
    now = now or datetime.utcnow()
    local_now = _redcap_local_now(now)
    days_back = (local_now.weekday() - WEEKLY_SURVEY_OPEN_WEEKDAY) % 7
    open_local = (local_now - timedelta(days=days_back)).replace(
        hour=WEEKLY_SURVEY_OPEN_HOUR, minute=0, second=0, microsecond=0)
    if open_local > local_now:  # same weekday, but before the release hour
        open_local -= timedelta(days=7)
    close_local = open_local + timedelta(hours=WEEKLY_SURVEY_OPEN_HOURS)
    opens_at = open_local + _utc_offset(open_local)
    closes_at = close_local + _utc_offset(close_local)
    return {"opensAt": opens_at, "closesAt": closes_at, "isOpen": opens_at <= now < closes_at}


def parse_redcap_timestamp(value: Any) -> Optional[datetime]:
    """Parse a REDCap survey timestamp into a naive UTC datetime.

    REDCap writes the literal string `[not completed]` into `<form>_timestamp`
    when a survey was opened but never submitted, so the field being non-empty
    is NOT evidence of completion.
    """
    if not value or not isinstance(value, str):
        return None
    text = value.strip()
    if not text or text.startswith("["):
        return None
    for fmt in _REDCAP_TS_FORMATS:
        try:
            local = datetime.strptime(text, fmt)
        except ValueError:
            continue
        return local + _utc_offset(local)
    return None


def _iso(dt: Optional[datetime]) -> Optional[str]:
    return dt.isoformat() + "Z" if dt else None


def summarize_weekly_survey_instance(row: Dict[str, Any]) -> Dict[str, Any]:
    """Derive completion for a single repeat instance of the weekly battery.

    Complete = every questionnaire submitted (status 2). The resources page is
    reported (`resourcesSubmitted`) but never required; if it WAS submitted the
    battery is complete regardless, since REDCap only serves it after SWLS.
    `instrumentsCompleted` / `instrumentsTotal` count questionnaires only, so
    the participant-facing "x of y sections" never asks for the resources page.
    """
    per_instrument = []
    completed = 0
    timestamps = []
    questionnaire_timestamps = []
    for instrument in WEEKLY_SURVEY_INSTRUMENTS:
        status = str(row.get(f"{instrument}_complete") or "").strip()
        ts = parse_redcap_timestamp(row.get(f"{instrument}_timestamp"))
        is_complete = status == REDCAP_STATUS_COMPLETE
        is_questionnaire = instrument != WEEKLY_SURVEY_RESOURCES_PAGE
        if is_complete and is_questionnaire:
            completed += 1
        if ts:
            timestamps.append(ts)
            if is_questionnaire:
                questionnaire_timestamps.append(ts)
        per_instrument.append({
            "instrument": instrument,
            "complete": is_complete,
            "status": status or "0",
            "completedAt": _iso(ts),
            "questionnaire": is_questionnaire,
        })

    resources_submitted = str(
        row.get(f"{WEEKLY_SURVEY_RESOURCES_PAGE}_complete") or ""
    ).strip() == REDCAP_STATUS_COMPLETE
    is_complete = resources_submitted or completed == len(WEEKLY_SURVEY_QUESTIONNAIRES)

    last_activity = max(timestamps) if timestamps else None
    finished_at = None
    if is_complete:
        # When they did press Submit on the resources page that is the true end;
        # otherwise the last questionnaire (SWLS) they submitted is.
        finished_at = (
            parse_redcap_timestamp(row.get(f"{WEEKLY_SURVEY_RESOURCES_PAGE}_timestamp"))
            or (max(questionnaire_timestamps) if questionnaire_timestamps else None)
            or last_activity
        )

    try:
        instance = int(row.get("redcap_repeat_instance") or 1)
    except (TypeError, ValueError):
        instance = 1

    return {
        "instance": instance,
        "status": "completed" if is_complete else ("partial" if completed or last_activity else "none"),
        "complete": is_complete,
        "resourcesSubmitted": resources_submitted,
        "instrumentsCompleted": completed,
        "instrumentsTotal": len(WEEKLY_SURVEY_QUESTIONNAIRES),
        "completedAt": _iso(finished_at),
        "lastActivityAt": _iso(last_activity),
        "instruments": per_instrument,
        "_completed_at": finished_at,
        "_last_activity": last_activity,
    }


def summarize_weekly_survey(
    rows: List[Dict[str, Any]],
    now: Optional[datetime] = None,
    window_days: Optional[int] = None,
) -> Dict[str, Any]:
    """Summarize weekly-survey completion for the CURRENT release window
    (see current_survey_window): Thursday 08:00 to Saturday 08:00 REDCap time.

    `rows` are REDCap flat records for ONE participant, exported with
    `exportSurveyFields=true`. Rows for other events are ignored.
    `window_days` is accepted for backward compatibility and ignored: the
    rolling 7-day window is what mislabelled last Saturday's completion as
    this week's.
    """
    now = now or datetime.utcnow()
    window = current_survey_window(now)
    window_start, window_end = window["opensAt"], window["closesAt"]

    instances = []
    for row in rows or []:
        if row.get("redcap_event_name") and row["redcap_event_name"] != WEEKLY_SURVEY_EVENT:
            continue
        summary = summarize_weekly_survey_instance(row)
        if summary["status"] == "none":
            continue
        instances.append(summary)

    instances.sort(
        key=lambda s: (s["_last_activity"] or datetime.min, s["instance"]),
        reverse=True,
    )

    in_window = [
        s for s in instances
        if window_start <= (s["_last_activity"] or datetime.min) <= window_end
    ]
    completed_in_window = [s for s in in_window if s["complete"]]
    all_completed = [s for s in instances if s["complete"]]

    if completed_in_window:
        status = "completed"
        focus = completed_in_window[0]
    elif in_window:
        status = "partial"
        focus = in_window[0]
    else:
        status = "none"
        focus = instances[0] if instances else None

    last_completed = all_completed[0] if all_completed else None

    result = {
        "status": status,
        "completedInWindow": bool(completed_in_window),
        "startedInWindow": bool(in_window),
        "windowStart": _iso(window_start),
        "windowEnd": _iso(window_end),
        "windowOpen": window["isOpen"],
        "lastCompletedAt": last_completed["completedAt"] if last_completed else None,
        "lastCompletedInstance": last_completed["instance"] if last_completed else None,
        "lastActivityAt": focus["lastActivityAt"] if focus else None,
        "instrumentsCompleted": focus["instrumentsCompleted"] if focus else 0,
        "instrumentsTotal": len(WEEKLY_SURVEY_QUESTIONNAIRES),
        "currentInstance": focus["instance"] if focus else None,
        "totalCompleted": len(all_completed),
        "instances": [
            {k: v for k, v in s.items() if not k.startswith("_")}
            for s in instances
        ],
    }
    result.update(weekly_survey_email_variables(result, focus))
    return result


def _friendly_date(iso_value: Optional[str]) -> Optional[str]:
    if not iso_value:
        return None
    try:
        return datetime.strptime(iso_value[:10], "%Y-%m-%d").strftime("%b %-d")
    except ValueError:
        try:
            return datetime.strptime(iso_value[:10], "%Y-%m-%d").strftime("%b %d")
        except ValueError:
            return None


def weekly_survey_email_variables(
    summary: Dict[str, Any], focus: Optional[Dict[str, Any]] = None
) -> Dict[str, str]:
    """Render the weekly-survey status into the variables the email templates use."""
    status = summary.get("status")
    done = summary.get("instrumentsCompleted") or 0
    total = summary.get("instrumentsTotal") or len(WEEKLY_SURVEY_QUESTIONNAIRES)

    if status == "completed":
        when = _friendly_date(
            (focus or {}).get("completedAt") or summary.get("lastCompletedAt")
        )
        label = "Completed"
        detail = f"completed{f' on {when}' if when else ''}"
        line = f"📝 Weekly Survey: ✅ Completed{f' {when}' if when else ''}"
    elif status == "partial":
        label = "Started, not finished"
        detail = f"started ({done} of {total} sections done)"
        line = (
            f"📝 Weekly Survey: ⏳ Started but not finished "
            f"({done} of {total} sections) — it only takes a few minutes to wrap up"
        )
    elif summary.get("windowOpen"):
        label = "Not completed (open now)"
        detail = "not completed yet — open until Saturday 8am ET"
        line = "📝 Weekly Survey: ⬜ Not completed yet — it's open until Saturday 8am ET and only takes a few minutes"
    else:
        label = "Not completed"
        detail = "not completed this week"
        line = "📝 Weekly Survey: ⬜ Not completed this week — we'd love to have the next one when it opens Thursday"

    return {
        "weekly_survey_status": label,
        "weekly_survey_detail": detail,
        "weekly_survey_line": line,
    }


# The subset of the summary that compliance email templates substitute.
WEEKLY_SURVEY_TEMPLATE_KEYS = (
    "weekly_survey_status",
    "weekly_survey_detail",
    "weekly_survey_line",
)

# Used when REDCap is unreachable — the email must still render.
WEEKLY_SURVEY_UNAVAILABLE = {
    "weekly_survey_status": "Unknown",
    "weekly_survey_detail": "status unavailable",
    "weekly_survey_line": "📝 Weekly Survey: status unavailable",
}


# ---------------------------------------------------------------------------
# Reminders
# ---------------------------------------------------------------------------

REMINDERS_EVENT = "reminders_arm_1"
REMINDERS_FORM = "reminders"

# Fallback labels, used when the REDCap data dictionary can't be reached. Kept in
# the order Justine laid the instrument out.
REMINDER_FIELD_LABELS = {
    "reminder_wkly": "Weekly survey reminder",
    "reminder_baseline": "Baseline survey reminder",
    "reminder_exit": "Exit survey reminder",
    "interview_late": "Participation interview: LATE",
    "interview_no_show": "Participation interview: NO SHOW",
    "ic_drop": "Drop off at informed consent",
    "interview_reminder": "Participation interview: MANUAL REMINDER",
    "post_interv_not_eligible": "Post interview follow-up: NOT ELIGIBLE",
    "post_interv_eligible": "Post interview follow-up: ELIGIBLE TO ENROLL",
    "participant_welcome_manual": "Participant welcome email (manual)",
    "eligible_interview_manual": "ELIGIBLE (manual)",
    "not_eligible_interv_manual": "NOT ELIGIBLE (manual)",
}
REMINDER_FIELDS = tuple(REMINDER_FIELD_LABELS)

REMINDER_CHOICE_LABELS = {"1": "Send", "0": "Cancel"}

_TAG_RE = re.compile(r"<[^>]+>")


def strip_html(value: str) -> str:
    """REDCap rich-text labels arrive as HTML; notes should show plain text."""
    if not value:
        return ""
    text = _TAG_RE.sub(" ", value)
    return re.sub(r"\s+", " ", html.unescape(text)).strip()


def parse_choices(raw: str) -> Dict[str, str]:
    """Parse a REDCap `select_choices_or_calculations` string into {code: label}."""
    choices = {}
    for part in (raw or "").split("|"):
        code, sep, label = part.partition(",")
        if not sep:
            continue
        code = code.strip()
        label = strip_html(label).rstrip(",").strip()
        if code:
            choices[code] = label or code
    return choices


def summarize_reminders(
    row: Optional[Dict[str, Any]],
    labels: Optional[Dict[str, str]] = None,
    choices: Optional[Dict[str, Dict[str, str]]] = None,
) -> Dict[str, Any]:
    """Turn the `reminders` instrument row into a display-ready list.

    Returns every reminder switch, set or not, so staff can see at a glance which
    automated contacts are armed for this participant.
    """
    row = row or {}
    labels = labels or {}
    choices = choices or {}

    items = []
    set_count = 0
    for field in REMINDER_FIELDS:
        raw = str(row.get(field) or "").strip()
        field_choices = choices.get(field) or REMINDER_CHOICE_LABELS
        value_label = field_choices.get(raw) if raw else None
        if raw:
            set_count += 1
        items.append({
            "field": field,
            "label": labels.get(field) or REMINDER_FIELD_LABELS[field],
            "value": raw or None,
            "valueLabel": value_label or ("Not set" if not raw else raw),
            "send": raw == "1",
            "cancelled": raw == "0",
        })

    status = str(row.get(f"{REMINDERS_FORM}_complete") or "").strip()
    return {
        "hasData": set_count > 0,
        "setCount": set_count,
        "total": len(REMINDER_FIELDS),
        "formStatus": status or None,
        "updatedAt": _iso(parse_redcap_timestamp(row.get(f"{REMINDERS_FORM}_timestamp"))),
        "reminders": items,
    }


# ---------------------------------------------------------------------------
# REDCap fetches
# ---------------------------------------------------------------------------

def _redcap_post(payload: Dict[str, Any], timeout: int = 30) -> Any:
    if not config.REDCAP_API_URL or not config.REDCAP_API_TOKEN:
        raise RuntimeError("REDCap API not configured")
    resp = http_requests.post(
        config.REDCAP_API_URL,
        data={"token": config.REDCAP_API_TOKEN, "format": "json",
              "returnFormat": "json", **payload},
        timeout=timeout,
    )
    if resp.status_code != 200:
        raise RuntimeError(f"REDCap API error {resp.status_code}: {resp.text[:200]}")
    return resp.json()


def fetch_weekly_survey_rows(record_id: str) -> List[Dict[str, Any]]:
    """Export every weekly-survey repeat instance for one record."""
    rows = _redcap_post({
        "content": "record",
        "type": "flat",
        "records[0]": record_id,
        "events[0]": WEEKLY_SURVEY_EVENT,
        "exportSurveyFields": "true",
    }, timeout=60)
    return [r for r in rows if isinstance(r, dict)]


_reminder_meta_cache: Dict[str, Any] = {"at": 0.0, "labels": {}, "choices": {}}
_REMINDER_META_TTL = 3600


def fetch_reminder_metadata() -> Dict[str, Any]:
    """Labels/choices for the reminders instrument, cached for an hour.

    Read from REDCap rather than hardcoded so renaming a reminder in REDCap shows
    up in the dashboard; falls back to the static map on any failure.
    """
    now = time.time()
    if _reminder_meta_cache["labels"] and now - _reminder_meta_cache["at"] < _REMINDER_META_TTL:
        return _reminder_meta_cache

    try:
        meta = _redcap_post({"content": "metadata", "forms[0]": REMINDERS_FORM})
        labels, choices = {}, {}
        for field in meta:
            name = field.get("field_name")
            if not name:
                continue
            labels[name] = strip_html(field.get("field_label") or "") or name
            parsed = parse_choices(field.get("select_choices_or_calculations") or "")
            if parsed:
                choices[name] = parsed
        if labels:
            _reminder_meta_cache.update({"at": now, "labels": labels, "choices": choices})
    except Exception as e:
        logger.warning(f"[REDCap] reminder metadata fetch failed, using static labels: {e}")

    return _reminder_meta_cache


def fetch_reminders(record_id: str) -> Dict[str, Any]:
    """Fetch and summarize the reminders switchboard for one record."""
    # Export by form (not field list) so REDCap also returns `reminders_complete`
    # and `reminders_timestamp`, which it only emits for whole-form exports.
    rows = _redcap_post({
        "content": "record",
        "type": "flat",
        "records[0]": record_id,
        "events[0]": REMINDERS_EVENT,
        "forms[0]": REMINDERS_FORM,
        "exportSurveyFields": "true",
    })

    row = next((r for r in rows if isinstance(r, dict)), None)
    meta = fetch_reminder_metadata()
    return summarize_reminders(row, meta.get("labels"), meta.get("choices"))
