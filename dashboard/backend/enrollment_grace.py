"""Which enrollment-link secrets a participant record currently honours.

Why (2026-12-23): every "send login link" mints a new secret and used to
invalidate the previous one instantly. Coordinators press send twice when the
first email seems slow, the participant taps whichever email arrived first,
and the app sits on "awaiting sign-in link" (416975329 on 12-21, 130389330 on
12-22: six refused taps starting ONE second after the second send). Now the
previous secret stays valid for GRACE_HOURS after a rotation, so both emails
work. Only the two most recent secrets are ever honoured.

Pure functions; the Firestore reads/writes live in main.py.
"""
from __future__ import annotations

from datetime import datetime, timedelta, timezone
from typing import Any, Dict, List, Optional

GRACE_HOURS = 24

CURRENT_KEY = "enrollmentSecretHash"
CURRENT_AT_KEY = "enrollmentSecretUpdatedAt"
PREVIOUS_KEY = "enrollmentSecretHashPrev"
PREVIOUS_ROTATED_AT_KEY = "enrollmentSecretPrevRotatedAt"


def _aware(value: Any) -> Optional[datetime]:
    if value is None:
        return None
    if isinstance(value, datetime):
        return value if value.tzinfo else value.replace(tzinfo=timezone.utc)
    try:
        dt = datetime.fromisoformat(str(value).replace("Z", "+00:00"))
        return dt if dt.tzinfo else dt.replace(tzinfo=timezone.utc)
    except ValueError:
        return None


def rotation_payload(existing: Optional[Dict[str, Any]], new_hash: str, now: datetime) -> Dict[str, Any]:
    """Fields to merge into the participant record when a new link is issued:
    the new hash becomes current; the old current (if any) becomes previous,
    stamped with the rotation time so the grace window can expire it."""
    payload: Dict[str, Any] = {CURRENT_KEY: new_hash, CURRENT_AT_KEY: now}
    old = (existing or {}).get(CURRENT_KEY)
    if old and old != new_hash:
        payload[PREVIOUS_KEY] = old
        payload[PREVIOUS_ROTATED_AT_KEY] = now
    return payload


def candidate_hashes(record: Optional[Dict[str, Any]], now: datetime,
                     grace_hours: int = GRACE_HOURS) -> List[str]:
    """Hashes a presented secret may match: the current one, plus the previous
    one while it is inside the grace window. Empty when the record has none."""
    record = record or {}
    out: List[str] = []
    cur = record.get(CURRENT_KEY)
    if cur:
        out.append(cur)
    prev = record.get(PREVIOUS_KEY)
    rotated = _aware(record.get(PREVIOUS_ROTATED_AT_KEY))
    if prev and rotated is not None:
        now_aware = now if now.tzinfo else now.replace(tzinfo=timezone.utc)
        if now_aware - rotated <= timedelta(hours=grace_hours) and prev not in out:
            out.append(prev)
    return out
