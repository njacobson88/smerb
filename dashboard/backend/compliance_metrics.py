"""Check-in (EMA) compliance for the overview: one definition, three code paths.

Why (2026-12-21, PI): the overview divided check-ins by 3 x the number of
days that had ANY activity, so a participant who used the app two days out
of seven showed the compliance of those two days; and the study-wide figure
was the plain mean of those percentages over every enrolled participant,
including people who had not started yet (counted as 0). Achilles's offline
script counted every calendar day between a participant's first and last
observed day instead, pooled over participant-days. Neither used the study
start date the study actually records.

Definition used here:
  expected  = EMA_PROMPTS_PER_DAY for every calendar day that is inside BOTH
              the requested window and the participant's study period
              [studyStartDate, studyStartDate + STUDY_DAYS - 1], and not after
              today. Quiet days count. Days before the start or after the
              90-day period do not. A participant with no such day has no
              compliance (None), not 0%.
  completed = check-ins on those days, at most EMA_PROMPTS_PER_DAY per day
              (a fourth check-in in one day is not credit for a missed day).
  pooled    = sum(completed) / sum(expected) over participants (the share of
              all prompted check-ins the study received).
  mean      = average of per-participant rates (the typical participant).

Days are the dashboard's day keys (server-local = UTC), the same keys the
per-day summary cache uses. Pure functions; unit tested.
"""
from __future__ import annotations

from datetime import date, timedelta
from typing import Any, Dict, Iterable, List, Optional

STUDY_DAYS = 90


def _to_date(value: Any) -> Optional[date]:
    if value is None:
        return None
    if isinstance(value, date) and not hasattr(value, "hour"):
        return value
    if hasattr(value, "date"):
        return value.date()
    try:
        return date.fromisoformat(str(value)[:10])
    except ValueError:
        return None


def study_period(study_start: Any, today: date, study_days: int = STUDY_DAYS):
    """(first, last) calendar day of the countable study period, or None when
    the participant has no start date or has not started yet."""
    start = _to_date(study_start)
    if start is None or start > today:
        return None
    last = min(today, start + timedelta(days=study_days - 1))
    return start, last


def expected_days(study_start: Any, window_start: Any, window_end: Any, today: date,
                  study_days: int = STUDY_DAYS) -> int:
    """Number of countable days: window ∩ study period ∩ (<= today)."""
    period = study_period(study_start, today, study_days)
    if period is None:
        return 0
    ws, we = _to_date(window_start), _to_date(window_end)
    if ws is None or we is None:
        return 0
    first = max(period[0], ws)
    last = min(period[1], we)
    return max(0, (last - first).days + 1)


def completed_checkins(days: Iterable[Dict[str, Any]], study_start: Any, window_start: Any,
                       window_end: Any, today: date, per_day: int,
                       study_days: int = STUDY_DAYS) -> int:
    """Check-ins on countable days, capped at `per_day` per day. `days` rows
    carry 'date' (YYYY-MM-DD) and 'checkins'."""
    period = study_period(study_start, today, study_days)
    if period is None:
        return 0
    ws, we = _to_date(window_start), _to_date(window_end)
    first = max(period[0], ws) if ws else period[0]
    last = min(period[1], we) if we else period[1]
    total = 0
    for row in days or []:
        d = _to_date(row.get("date"))
        if d is None or d < first or d > last:
            continue
        total += min(per_day, int(row.get("checkins") or 0))
    return total


def rate(completed: int, expected: int) -> Optional[int]:
    """Whole-number percentage, or None when nothing was expected."""
    if expected <= 0:
        return None
    return min(100, int(round(100 * completed / expected)))


def compliance_fields(days: Iterable[Dict[str, Any]], study_start: Any, window_start: Any,
                      window_end: Any, today: date, per_day: int,
                      all_days: Optional[Dict[str, Dict[str, Any]]] = None,
                      study_days: int = STUDY_DAYS) -> Dict[str, Any]:
    """The overview row fields. `days` covers the window; `all_days` (the
    per-day summary cache, keyed by date) covers the whole study when known,
    for the since-start figure."""
    days = list(days or [])
    exp = expected_days(study_start, window_start, window_end, today, study_days) * per_day
    done = completed_checkins(days, study_start, window_start, window_end, today, per_day, study_days)
    out: Dict[str, Any] = {
        "overallCompliance": rate(done, exp),
        "complianceExpected": exp,
        "complianceCompleted": done,
    }
    if all_days is not None:
        period = study_period(study_start, today, study_days)
        if period is None:
            out.update(studyCompliance=None, studyExpected=0, studyCompleted=0)
        else:
            rows = [{"date": d, **(v or {})} for d, v in all_days.items()]
            s_exp = expected_days(study_start, period[0], period[1], today, study_days) * per_day
            s_done = completed_checkins(rows, study_start, period[0], period[1], today, per_day, study_days)
            out.update(studyCompliance=rate(s_done, s_exp), studyExpected=s_exp, studyCompleted=s_done)
    return out


def aggregate(rows: Iterable[Dict[str, Any]], expected_key: str = "complianceExpected",
              completed_key: str = "complianceCompleted", rate_key: str = "overallCompliance") -> Dict[str, Any]:
    """Study-wide pooled rate and mean of participant rates, over participants
    with something expected (pre-start / unknown-start participants excluded)."""
    rows = [r for r in rows if int(r.get(expected_key) or 0) > 0]
    exp = sum(int(r.get(expected_key) or 0) for r in rows)
    done = sum(int(r.get(completed_key) or 0) for r in rows)
    rates: List[int] = [int(r.get(rate_key)) for r in rows if r.get(rate_key) is not None]
    return {
        "pooled": rate(done, exp),
        "mean": int(round(sum(rates) / len(rates))) if rates else None,
        "participants": len(rows),
        "expected": exp,
        "completed": done,
    }
