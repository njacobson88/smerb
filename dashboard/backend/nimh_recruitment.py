"""NIMH Recruitment Milestone Report (RMR) numbers for the dashboard.

Read-only. Nothing here writes to REDCap or Firestore.

The NIMH RMR for MH141030 asks, once per period, for three CUMULATIVE counts:
Total, Racial Minority and Hispanic Ethnicity recruitment. This module pulls
the qualified participants from REDCap (project 1884), classifies them with
the rules below, and lays the cumulative counts against the target schedule
the PI entered in the RMR on 2026-12-08 (re-based plan: 27-28 enrollments per
month from December 2026 to a final 800 / 260 / 184 by 2029-04-01).

Counting rules (PI, 2026-12-18):
  Enrolled          `subj_qualified` = 1 on the interview event, with an app id.
  Basis "enrolled"  DEFAULT (PI, 2026-12-18): counted from the intake
                    interview date (`nda_interview_date`, falling back to the
                    consent date).
  Basis "started"   counted from `participation_start_date` (the RMR actual of
                    30 for 2026-12-01 matches this: 30 had started by Dec 1,
                    31 had completed the interview).
  Racial minority   any `participant_race` box other than White checked
                    (Indigenous American/Alaska Native, Asian, Black, Native
                    Hawaiian/Pacific Islander, Another race) - "more than one
                    race" counts. "Prefer not to answer" alone = unknown, not
                    counted.
  Hispanic          any Yes box in `hispanic_latino_spanish` (Mexican, Puerto
                    Rican, Cuban, another Hispanic/Latino/Spanish origin).
                    "Prefer not to answer" alone = unknown, not counted.

Pure functions first (unit tested); `fetch_redcap_rows` does the one read.
"""
from __future__ import annotations

import threading
import time
from datetime import date, datetime, timedelta
from typing import Any, Dict, Iterable, List, Optional

# --------------------------------------------------------------------------
# Target schedule, copied from the RMR page (record #2472926) on 2026-12-18.
# (period date, total, racial minority, hispanic) - cumulative "Current Target".
# --------------------------------------------------------------------------
TARGET_SCHEDULE: List[tuple] = [
    ("2025-04-01", 0, 0, 0),
    ("2025-08-01", 0, 0, 0),
    ("2025-12-01", 0, 0, 0),
    ("2026-04-01", 10, 3, 2),
    ("2026-08-01", 60, 20, 14),
    ("2026-12-01", 130, 42, 30),
    ("2027-01-01", 58, 19, 13),
    ("2027-02-01", 86, 28, 20),
    ("2027-03-01", 113, 37, 26),
    ("2027-04-01", 141, 46, 32),
    ("2027-05-01", 168, 55, 39),
    ("2027-06-01", 196, 64, 45),
    ("2027-07-01", 223, 73, 51),
    ("2027-08-01", 251, 81, 58),
    ("2027-09-01", 278, 90, 64),
    ("2027-10-01", 306, 99, 70),
    ("2027-11-01", 333, 108, 77),
    ("2027-12-01", 361, 117, 83),
    ("2028-01-01", 388, 126, 89),
    ("2028-02-01", 416, 135, 96),
    ("2028-03-01", 443, 144, 102),
    ("2028-04-01", 470, 153, 108),
    ("2028-05-01", 498, 162, 115),
    ("2028-06-01", 525, 171, 121),
    ("2028-07-01", 553, 180, 127),
    ("2028-08-01", 580, 189, 133),
    ("2028-09-01", 608, 198, 140),
    ("2028-10-01", 635, 206, 146),
    ("2028-11-01", 663, 215, 152),
    ("2028-12-01", 690, 224, 159),
    ("2029-01-01", 718, 233, 165),
    ("2029-02-01", 745, 242, 171),
    ("2029-03-01", 773, 251, 178),
    ("2029-04-01", 800, 260, 184),
]

# Actuals already entered in the RMR (for the "does our rule reproduce what
# was entered" check shown on the page).
RMR_ENTERED_ACTUALS: Dict[str, tuple] = {
    "2025-12-01": (0, 0, 0),
    "2026-04-01": (0, 0, 0),
    "2026-08-01": (0, 0, 0),
    "2026-12-01": (30, 13, 3),
}

RECRUITMENT_OPENED = "2026-08-29"
CATEGORIES = ("total", "racial", "hispanic")
CATEGORY_LABELS = {
    "total": "Total",
    "racial": "Racial Minority",
    "hispanic": "Hispanic Ethnicity",
}

# REDCap fields the report reads (project 1884).
REDCAP_FIELDS = [
    "record_id", "subj_qualified", "socialscope_app_id",
    "participation_start_date", "nda_interview_date", "ic_date",
    "participant_race", "hispanic_latino_spanish",
]
RACE_MINORITY_CODES = {1, 2, 3, 4, 6}  # everything but White (5) / prefer not (7)
RACE_WHITE_CODE = 5
HISPANIC_YES_CODES = {2, 3, 4, 5}      # 1 = No, 6 = prefer not to answer

BASES = ("started", "enrolled")


# --------------------------------------------------------------------------
# Parsing
# --------------------------------------------------------------------------
def _parse_date(value: Any) -> Optional[date]:
    if not value:
        return None
    s = str(value).strip()[:10]
    try:
        return date.fromisoformat(s)
    except ValueError:
        return None


def _checked(rec: Dict[str, Any], field: str, codes: Iterable[int]) -> set:
    return {c for c in codes if str(rec.get(f"{field}___{c}", "")).strip() == "1"}


def classify_race(codes: set) -> str:
    """'minority' | 'white' | 'unknown' from the checked participant_race codes."""
    if codes & RACE_MINORITY_CODES:
        return "minority"
    if RACE_WHITE_CODE in codes:
        return "white"
    return "unknown"


def classify_hispanic(codes: set) -> str:
    """'hispanic' | 'not_hispanic' | 'unknown' from hispanic_latino_spanish codes."""
    if codes & HISPANIC_YES_CODES:
        return "hispanic"
    if 1 in codes:
        return "not_hispanic"
    return "unknown"


def merge_redcap_rows(rows: Iterable[Dict[str, Any]]) -> Dict[str, Dict[str, Any]]:
    """One dict per record: first non-empty value of each field across events."""
    merged: Dict[str, Dict[str, Any]] = {}
    for row in rows:
        rid = str(row.get("record_id", "")).strip()
        if not rid:
            continue
        rec = merged.setdefault(rid, {})
        for k, v in row.items():
            if k in ("record_id", "redcap_event_name", "redcap_repeat_instrument",
                     "redcap_repeat_instance"):
                continue
            if v not in ("", None) and k not in rec:
                rec[k] = v
    return merged


def participants_from_rows(rows: Iterable[Dict[str, Any]]) -> List[Dict[str, Any]]:
    """Qualified participants (subj_qualified = 1 with an app id), classified."""
    out = []
    for rid, rec in merge_redcap_rows(rows).items():
        if str(rec.get("subj_qualified", "")).strip() != "1":
            continue
        app_id = str(rec.get("socialscope_app_id", "")).strip()
        if not app_id:
            continue
        interview = _parse_date(rec.get("nda_interview_date")) or _parse_date(rec.get("ic_date"))
        out.append({
            "record_id": rid,
            "app_id": app_id,
            "start_date": _parse_date(rec.get("participation_start_date")),
            "interview_date": interview,
            "race": classify_race(_checked(rec, "participant_race", range(1, 8))),
            "ethnicity": classify_hispanic(_checked(rec, "hispanic_latino_spanish", range(1, 7))),
        })
    return out


# --------------------------------------------------------------------------
# Counting
# --------------------------------------------------------------------------
def counting_date(p: Dict[str, Any], basis: str) -> Optional[date]:
    if basis == "started":
        return p.get("start_date") or p.get("interview_date")
    if basis == "enrolled":
        return p.get("interview_date") or p.get("start_date")
    raise ValueError(f"unknown basis {basis!r}")


def counts(participants: Iterable[Dict[str, Any]], as_of: date, basis: str,
           since: Optional[date] = None) -> Dict[str, int]:
    """Cumulative counts as of `as_of` (inclusive); with `since`, only those
    counted strictly after `since` (a window)."""
    total = racial = hispanic = race_unknown = eth_unknown = 0
    for p in participants:
        d = counting_date(p, basis)
        if d is None or d > as_of or (since is not None and d <= since):
            continue
        total += 1
        if p["race"] == "minority":
            racial += 1
        elif p["race"] == "unknown":
            race_unknown += 1
        if p["ethnicity"] == "hispanic":
            hispanic += 1
        elif p["ethnicity"] == "unknown":
            eth_unknown += 1
    return {"total": total, "racial": racial, "hispanic": hispanic,
            "raceUnknown": race_unknown, "ethnicityUnknown": eth_unknown}


def _ratio(actual: int, target: int) -> Optional[float]:
    if not target:
        return None
    return round(actual / target, 3)


def next_period(as_of: date) -> Optional[str]:
    """The first schedule period strictly after `as_of` (the one NIMH is
    waiting on; its actual is entered after the period date)."""
    for d, *_ in TARGET_SCHEDULE:
        if date.fromisoformat(d) > as_of:
            return d
    return None


def period_rows(participants: List[Dict[str, Any]], as_of: date, basis: str) -> List[Dict[str, Any]]:
    """One row per schedule period. Past periods get the cumulative actual as of
    their own date; the next pending period gets today's cumulative (provisional);
    later periods carry targets only."""
    pending = next_period(as_of)
    rows = []
    for d, t_total, t_racial, t_hisp in TARGET_SCHEDULE:
        pd = date.fromisoformat(d)
        targets = {"total": t_total, "racial": t_racial, "hispanic": t_hisp}
        row: Dict[str, Any] = {"period": d, "targets": targets, "kind": "future",
                               "actuals": None, "ratios": None, "entered": None}
        if pd <= as_of:
            row["kind"] = "past"
            row["actuals"] = counts(participants, pd, basis)
        elif d == pending:
            row["kind"] = "pending"
            row["actuals"] = counts(participants, as_of, basis)
        if row["actuals"] is not None:
            row["ratios"] = {c: _ratio(row["actuals"][c], targets[c]) for c in CATEGORIES}
        if d in RMR_ENTERED_ACTUALS:
            e = RMR_ENTERED_ACTUALS[d]
            row["entered"] = {"total": e[0], "racial": e[1], "hispanic": e[2]}
        rows.append(row)
    return rows


def months_between(a: date, b: date) -> int:
    return (b.year - a.year) * 12 + (b.month - a.month)


def month_bounds(ym: str) -> tuple:
    """(first day, last day) of a 'YYYY-MM' month."""
    start = date.fromisoformat(f"{ym}-01")
    nxt = (start.replace(day=28) + timedelta(days=4)).replace(day=1)
    return start, nxt - timedelta(days=1)


def default_report_month(today: date) -> str:
    """The month whose boundary (a 1st) is nearest to today: before the 16th
    that is this month's 1st, so the completed PREVIOUS month is reported;
    from the 16th on it is next month's 1st, so the CURRENT month (to date)."""
    this_first = today.replace(day=1)
    next_first = (this_first.replace(day=28) + timedelta(days=4)).replace(day=1)
    if (today - this_first).days < (next_first - today).days:
        prev_last = this_first - timedelta(days=1)
        return prev_last.strftime("%Y-%m")
    return today.strftime("%Y-%m")


# --------------------------------------------------------------------------
# Comment
# --------------------------------------------------------------------------
def _fmt_date(d: date) -> str:
    return f"{d.strftime('%B')} {d.day}, {d.year}"


def _pct(r: Optional[float]) -> str:
    return "n/a" if r is None else f"{round(r * 100)}%"


def _plural(n: int, word: str) -> str:
    return f"{n} {word}{'' if n == 1 else 's'}"


def build_comment(participants: List[Dict[str, Any]], month: str, today: date,
                  basis: str) -> str:
    """A brief, factual paragraph for the RMR comment box describing calendar
    `month` (to date, if it is still in progress) and where the cumulative
    numbers stand against the pending period."""
    start, end = month_bounds(month)
    as_of = min(end, today)
    partial = as_of < end
    since = start - timedelta(days=1)
    now = counts(participants, as_of, basis)
    month_new = counts(participants, as_of, basis, since=since)
    interviewed = counts(participants, as_of, "enrolled", since=since)
    pending = next_period(as_of)
    verb = "began participation" if basis == "started" else "enrolled"
    month_name = start.strftime("%B %Y")
    span = f"In {month_name} (through {_fmt_date(as_of)})" if partial else f"In {month_name}"

    first = f"Recruitment opened {_fmt_date(date.fromisoformat(RECRUITMENT_OPENED))}. " \
            f"{span}, {_plural(month_new['total'], 'participant')} {verb} " \
            f"({month_new['racial']} racial minority, {month_new['hispanic']} Hispanic)"
    if basis == "started":
        first += f" and {interviewed['total']} completed the intake interview"
    parts = [first + "."]

    scheduled = [p for p in participants if p.get("start_date") and p["start_date"] > as_of]
    if scheduled:
        months = sorted({(p["start_date"].year, p["start_date"].month) for p in scheduled})
        names = [date(y, m, 1).strftime("%B %Y") for y, m in months]
        rng = names[0] if len(names) == 1 else f"{names[0]} to {names[-1]}"
        parts.append(f"{_plural(len(scheduled), 'enrolled participant')} "
                     f"{'is' if len(scheduled) == 1 else 'are'} scheduled to begin in {rng}.")

    if pending:
        t = next(r for r in TARGET_SCHEDULE if r[0] == pending)
        ratios = [_pct(_ratio(now['total'], t[1])), _pct(_ratio(now['racial'], t[2])),
                  _pct(_ratio(now['hispanic'], t[3]))]
        parts.append(
            f"Cumulative as of {_fmt_date(as_of)}: {now['total']} total, {now['racial']} racial "
            f"minority, {now['hispanic']} Hispanic, against the {_fmt_date(date.fromisoformat(pending))} "
            f"targets of {t[1]}, {t[2]} and {t[3]} ({', '.join(ratios)})."
        )
        final = TARGET_SCHEDULE[-1]
        remaining_months = max(1, months_between(as_of, date.fromisoformat(final[0])))
        need = (final[1] - now["total"]) / remaining_months
        if partial:
            elapsed = (as_of - start).days + 1
            projected = month_new["total"] * ((end - start).days + 1) / elapsed
            rel = "above" if projected >= need else "below"
            parts.append(
                f"{month_new['total']} so far this month puts {start.strftime('%B')} on pace for about "
                f"{round(projected)}, {rel} the {round(need)} per month needed to reach {final[1]} "
                f"by {_fmt_date(date.fromisoformat(final[0]))}."
            )
        else:
            rel = "above" if month_new["total"] >= need else "below"
            parts.append(
                f"{start.strftime('%B')}'s {month_new['total']} is {rel} the {round(need)} per month "
                f"needed to reach {final[1]} by {_fmt_date(date.fromisoformat(final[0]))}."
            )

        def standing(cat: str, idx: int) -> str:
            r = _ratio(now[cat], t[idx])
            return "" if r is None else ("ahead of" if r >= 1 else "behind")
        parts.append(
            f"Racial-minority recruitment is {standing('racial', 2)} its target and Hispanic "
            f"recruitment is {standing('hispanic', 3)} its target for this period."
        )
    unknown = []
    if now["raceUnknown"]:
        unknown.append(f"{_plural(now['raceUnknown'], 'participant')} declined to report race")
    if now["ethnicityUnknown"]:
        unknown.append(f"{_plural(now['ethnicityUnknown'], 'participant')} declined to report ethnicity")
    if unknown:
        parts.append(f"({' and '.join(unknown)}; counted in the total only.)")
    return " ".join(parts)


# --------------------------------------------------------------------------
# Report
# --------------------------------------------------------------------------
def monthly_history(participants: List[Dict[str, Any]], as_of: date, basis: str) -> List[Dict[str, Any]]:
    """New counts per calendar month from the opening month to `as_of`."""
    first = date.fromisoformat(RECRUITMENT_OPENED).replace(day=1)
    out = []
    cur = first
    while cur <= as_of:
        nxt = (cur.replace(day=28) + timedelta(days=4)).replace(day=1)
        end = min(nxt - timedelta(days=1), as_of)
        c = counts(participants, end, basis, since=cur - timedelta(days=1))
        cum = counts(participants, end, basis)
        out.append({"month": cur.strftime("%Y-%m"), "new": c, "cumulative": cum,
                    "partial": end < nxt - timedelta(days=1)})
        cur = nxt
    return out


def build_report(rows: Iterable[Dict[str, Any]], month: str, today: date,
                 basis: str = "enrolled", fetched_at: Optional[str] = None) -> Dict[str, Any]:
    """Report for calendar `month` ('YYYY-MM'): counts as of the end of that
    month, or as of `today` while the month is still in progress."""
    if basis not in BASES:
        raise ValueError(f"basis must be one of {BASES}")
    start, end = month_bounds(month)
    as_of = min(end, today)
    participants = participants_from_rows(rows)
    pending = next_period(as_of)
    month_new = counts(participants, as_of, basis, since=start - timedelta(days=1))
    now = counts(participants, as_of, basis)
    alt = counts(participants, as_of, "enrolled" if basis == "started" else "started")
    pending_targets = None
    if pending:
        t = next(r for r in TARGET_SCHEDULE if r[0] == pending)
        pending_targets = {"total": t[1], "racial": t[2], "hispanic": t[3]}
    entry_table = []
    if pending_targets:
        for c in CATEGORIES:
            entry_table.append({
                "category": CATEGORY_LABELS[c],
                "key": c,
                "target": pending_targets[c],
                "actual": now[c],
                "ratio": _ratio(now[c], pending_targets[c]),
            })
    return {
        "month": month,
        "monthPartial": as_of < end,
        "monthNew": month_new,
        "asOf": as_of.isoformat(),
        "basis": basis,
        "fetchedAt": fetched_at,
        "recruitmentOpened": RECRUITMENT_OPENED,
        "pendingPeriod": pending,
        "pendingTargets": pending_targets,
        "cumulative": now,
        "cumulativeOtherBasis": alt,
        "enrolledTotal": len(participants),
        "scheduledFuture": sum(1 for p in participants
                               if p.get("start_date") and p["start_date"] > as_of),
        "entryTable": entry_table,
        "periods": period_rows(participants, as_of, basis),
        "monthly": monthly_history(participants, as_of, basis),
        "comment": build_comment(participants, month, today, basis),
        "definitions": {
            "started": "participation_start_date on or before the date",
            "enrolled": "intake interview (nda_interview_date, else consent date) on or before the date",
            "racial": "any participant_race box other than White (more than one race counts); 'prefer not to answer' alone is unknown",
            "hispanic": "any Yes in hispanic_latino_spanish; 'prefer not to answer' alone is unknown",
        },
    }


# --------------------------------------------------------------------------
# REDCap read (cached a few minutes; the export is ~3,000 rows)
# --------------------------------------------------------------------------
_CACHE: Dict[str, Any] = {"rows": None, "at": 0.0, "fetched_at": None}
_CACHE_LOCK = threading.Lock()
CACHE_SECONDS = 600


def fetch_redcap_rows(force: bool = False) -> tuple:
    """(rows, fetched_at_iso). Uses redcap_weekly._redcap_post (config token)."""
    with _CACHE_LOCK:
        fresh = _CACHE["rows"] is not None and time.time() - _CACHE["at"] < CACHE_SECONDS
        if fresh and not force:
            return _CACHE["rows"], _CACHE["fetched_at"]
    from redcap_weekly import _redcap_post  # local import: keeps this module importable in tests
    payload: Dict[str, Any] = {"content": "record", "type": "flat",
                               "rawOrLabel": "raw", "exportCheckboxLabel": "false"}
    for i, f in enumerate(REDCAP_FIELDS):
        payload[f"fields[{i}]"] = f
    rows = _redcap_post(payload, timeout=120)
    fetched_at = datetime.utcnow().isoformat(timespec="seconds") + "Z"
    with _CACHE_LOCK:
        _CACHE.update(rows=rows, at=time.time(), fetched_at=fetched_at)
    return rows, fetched_at
