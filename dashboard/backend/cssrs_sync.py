# C-SSRS REDCap Sync Module
# Handles fetching, transforming, and storing C-SSRS data from REDCap,
# and triggering crisis alerts when intent/planning/behavior items are endorsed.
#
# NOTE (2026-06-11): instrument + field names were corrected against the live
# REDCap data dictionary (project 1884). The previous values
# ("columbia_suicide_severity_rating_scale_cssrs_scree/pedia", "cssrs_scr_6",
# "cssrs_scr_total") did not exist, so the C-SSRS crisis pathway never fired.
# Crisis trigger rule = standard C-SSRS high-risk criterion (active ideation
# with intent OR plan, OR any suicidal behavior). The clinical team should
# confirm these trigger rules and run a live REDCap test save.

from datetime import datetime
import requests as http_requests

# REDCap instrument (form) names — must match what the DET sends.
CSSRS_SCREEN_INSTRUMENT = "cssrs_screener"
CSSRS_WEEKLY_INSTRUMENT = "cssrs_weekly"
CSSRS_PEDIATRIC_INSTRUMENT = "cssrs_pediatrics"
CSSRS_INSTRUMENTS = (CSSRS_SCREEN_INSTRUMENT, CSSRS_WEEKLY_INSTRUMENT, CSSRS_PEDIATRIC_INSTRUMENT)

# Per-form field maps: item key -> REDCap field name. Reading a missing field
# yields None (safe); we fetch the whole form so an unknown field never 400s.
# "behavior" = every behavior item (display + severity). "recent_behavior" = the
# subset that reflects CURRENT risk and can trigger a crisis alert. PI decision
# 2026-10-15: a LIFETIME-only endorsement (cssrs_scr_6a / weekly item 6) is
# history, not an emergency — it is shown on the Risk Assessment Summary but
# does not page anyone or text the participant. Past-3-months behavior does.
SCREEN_FIELDS = {
    "ideation": ["cssrs_scr_1", "cssrs_scr_2", "cssrs_scr_3", "cssrs_scr_4", "cssrs_scr_5"],
    "behavior": ["cssrs_scr_6a", "cssrs_scr_6b"],
    "recent_behavior": ["cssrs_scr_6b"],
    "score": "cssrs_scr_risk_score",
    "risk_level": "cssrs_scr_risk_level",
}
WEEKLY_FIELDS = {
    "ideation": ["cssrs_scr_1cssrs_wkly", "cssrs_scr_2cssrs_wkly", "cssrs_scr_3cssrs_wkly",
                 "cssrs_scr_4cssrs_wkly", "cssrs_scr_5cssrs_wkly"],
    "behavior": ["cssrs_scr_6cssrs_wkly", "cssrs_scr_6_last3mcssrs_wkly"],
    "recent_behavior": ["cssrs_scr_6_last3mcssrs_wkly"],
    "score": "cssrs_weekly_score",
    "risk_level": "cssrs_wkly_risk_level",
}
PEDIATRIC_FIELDS = {
    "ideation": ["cssrs_ped_1", "cssrs_ped_2", "cssrs_ped_3", "cssrs_ped_4", "cssrs_ped_5"],
    "behavior": ["cssrs_ped_6a", "cssrs_ped_6b", "cssrs_ped_6c", "cssrs_ped_6d"],
    # The pediatric/interview form has no lifetime-vs-recent split in REDCap;
    # its behavior items keep triggering (unchanged).
    "recent_behavior": ["cssrs_ped_6a", "cssrs_ped_6b", "cssrs_ped_6c", "cssrs_ped_6d"],
    "score": "cssrs_ped_risk_score",
    "risk_level": "cssrs_ped_risk_level",
}

CSSRS_ITEM_LABELS = {
    1: "1. Wish to be Dead",
    2: "2. Non-Specific Active Suicidal Thoughts",
    3: "3. Active Suicidal Ideation with Any Methods (Not Plan)",
    4: "4. Active Suicidal Ideation with Some Intent to Act",
    5: "5. Active Suicidal Ideation with Specific Plan and Intent",
}

# Behavior-item display labels per form (field name -> label)
_BEHAVIOR_LABELS = {
    "cssrs_scr_6a": "6a. Suicidal Behavior (Lifetime)",
    "cssrs_scr_6b": "6b. Suicidal Behavior (Past 3 Months)",
    "cssrs_scr_6cssrs_wkly": "6. Suicidal Behavior (Lifetime)",
    "cssrs_scr_6_last3mcssrs_wkly": "6a. Suicidal Behavior (Past 3 Months)",
    "cssrs_ped_6a": "Actual Attempt",
    "cssrs_ped_6b": "Interrupted Attempt",
    "cssrs_ped_6c": "Aborted Attempt",
    "cssrs_ped_6d": "Preparatory Acts",
}

# Back-compat exports consumed by risk_assessment.py. Union of every form's
# intent/plan/behavior trigger fields (used to highlight trigger rows).
CSSRS_CRISIS_TRIGGER_FIELDS = [
    "cssrs_scr_4", "cssrs_scr_5", "cssrs_scr_6a", "cssrs_scr_6b",
    "cssrs_scr_4cssrs_wkly", "cssrs_scr_5cssrs_wkly",
    "cssrs_scr_6cssrs_wkly", "cssrs_scr_6_last3mcssrs_wkly",
    "cssrs_ped_4", "cssrs_ped_5", "cssrs_ped_6a", "cssrs_ped_6b",
    "cssrs_ped_6c", "cssrs_ped_6d",
]
CSSRS_SCREEN_LABELS = {
    "cssrs_scr_1": "1. Wish to be Dead",
    "cssrs_scr_2": "2. Non-Specific Active Suicidal Thoughts",
    "cssrs_scr_3": "3. Active Suicidal Ideation with Any Methods (Not Plan)",
    "cssrs_scr_4": "4. Active Suicidal Ideation with Some Intent to Act",
    "cssrs_scr_5": "5. Active Suicidal Ideation with Specific Plan and Intent",
    "cssrs_scr_6a": "6a. Suicidal Behavior (Lifetime)",
    "cssrs_scr_6b": "6b. Suicidal Behavior (Past 3 Months)",
}

# Legacy pediatric ideation/behavior key names that risk_assessment.py reads.
_PED_IDEATION_KEYS = {
    "cssrs_ped_1": "wish_to_be_dead",
    "cssrs_ped_2": "nonspecific_thoughts",
    "cssrs_ped_3": "ideation_with_methods",
    "cssrs_ped_4": "ideation_with_intent",
    "cssrs_ped_5": "ideation_with_plan",
}
_PED_BEHAVIOR_KEYS = {
    "cssrs_ped_6a": "actual_attempt",
    "cssrs_ped_6b": "interrupted_attempt",
    "cssrs_ped_6c": "aborted_attempt",
    "cssrs_ped_6d": "preparatory_acts",
}


def _form_for(instrument):
    if instrument == CSSRS_WEEKLY_INSTRUMENT:
        return WEEKLY_FIELDS
    if instrument == CSSRS_PEDIATRIC_INSTRUMENT:
        return PEDIATRIC_FIELDS
    return SCREEN_FIELDS


def _yn(val):
    """REDCap yesno (1/0) -> bool. Anything else (incl. '') -> None."""
    if val == "1":
        return True
    if val == "0":
        return False
    return None


def _nonempty(val):
    return val.strip() if val and str(val).strip() else None


def _instance_of(row):
    """redcap_repeat_instance as an int (0 for the non-repeating base row)."""
    try:
        return int(str(row.get("redcap_repeat_instance", "") or "").strip() or 0)
    except (TypeError, ValueError):
        return 0


def select_cssrs_row(records, instrument, repeat_instance=None):
    """Pick the one REDCap row to sync from a form export.

    * Only rows with at least one answered item count (a blank row must never
      overwrite a real assessment).
    * On a REPEATING event (weekly C-SSRS) the export returns every instance.
      The DET names the instance that was just saved -> use exactly that row.
      Without an instance (backfill / repair) use the LATEST answered instance.
      Until 2026-12-14 this took the FIRST answered row, i.e. week 1 forever.
    """
    fmap = _form_for(instrument)
    answered = [r for r in records
                if any(str(r.get(f, "")).strip() for f in (fmap["ideation"] + fmap["behavior"]))]
    if not answered:
        return None
    if repeat_instance not in (None, "", 0, "0"):
        try:
            want = int(str(repeat_instance).strip())
        except (TypeError, ValueError):
            want = None
        if want is not None:
            for r in answered:
                if _instance_of(r) == want:
                    return r
            return None   # that instance exists but has no answers yet
    return max(answered, key=_instance_of)


def fetch_redcap_cssrs(record_id, instrument, event_name, config, repeat_instance=None):
    """Fetch the C-SSRS form from REDCap. Requests the whole FORM (not a field
    list) so an unexpected/renamed field can never cause a 400 — robustness the
    previous field-enumeration approach lacked. See select_cssrs_row for which
    row of a repeating event is returned."""
    data = {
        "token": config.REDCAP_API_TOKEN,
        "content": "record",
        "format": "json",
        "records[0]": record_id,
        "forms[0]": instrument,
        "returnFormat": "json",
    }
    if event_name or config.REDCAP_TRIGGER_EVENT:
        data["events[0]"] = event_name or config.REDCAP_TRIGGER_EVENT

    resp = http_requests.post(config.REDCAP_API_URL, data=data, timeout=30)
    if resp.status_code != 200:
        raise Exception(f"REDCap API error: {resp.status_code} {resp.text}")

    records = resp.json()
    if not records:
        raise Exception(f"No record found for record_id={record_id}")

    # Only a row that actually has C-SSRS items answered counts. Returning an
    # empty row used to write a blank assessment over `latest_screen` when the
    # post-qualify backfill asked for the screener on the interview event
    # (found 2026-12-11 on a participant whose screener item 1 was endorsed).
    row = select_cssrs_row(records, instrument, repeat_instance)
    if row is None:
        raise CssrsNoData(
            f"{instrument} has no answered items for record {record_id} on event "
            f"{event_name or config.REDCAP_TRIGGER_EVENT}"
            + (f" instance {repeat_instance}" if repeat_instance not in (None, "") else ""))
    return row


class CssrsNoData(Exception):
    """The requested C-SSRS form exists but no item is answered (or the form is
    not on that event). Callers skip the sync instead of writing a blank."""


# Which longitudinal event each C-SSRS form lives on. The screener is on the
# consent/screener event, NOT the interview event the qualify DET names.
CSSRS_HOME_EVENT = {
    CSSRS_SCREEN_INSTRUMENT: "consent__screener_arm_1",
    CSSRS_PEDIATRIC_INSTRUMENT: "interview_arm_1",
    CSSRS_WEEKLY_INSTRUMENT: "weekly_survey_arm_1",
}


def _transform_cssrs(redcap_data, instrument):
    """Unified transform for screener / weekly / pediatric forms.
    Emits BOTH the clean trigger/severity fields AND the legacy display shapes
    that risk_assessment.py consumes: `questions` (field -> {label,value,raw})
    for screener/weekly, and named `ideation`/`behavior` dicts for pediatric."""
    fmap = _form_for(instrument)
    is_pediatric = instrument == CSSRS_PEDIATRIC_INSTRUMENT

    # questions: field -> {label, value, raw} (covers ideation 1-5 + behavior)
    questions = {}
    for i, field in enumerate(fmap["ideation"], start=1):
        questions[field] = {
            "label": CSSRS_ITEM_LABELS.get(i, f"Item {i}"),
            "value": _yn(redcap_data.get(field, "")),
            "raw": redcap_data.get(field, ""),
        }
    for field in fmap["behavior"]:
        questions[field] = {
            "label": _BEHAVIOR_LABELS.get(field, field),
            "value": _yn(redcap_data.get(field, "")),
            "raw": redcap_data.get(field, ""),
        }

    # Legacy named shapes for the pediatric risk-PDF section
    ped_ideation = {
        name: _yn(redcap_data.get(f, "")) for f, name in _PED_IDEATION_KEYS.items()
    } if is_pediatric else {}
    ped_behavior = {
        name: _yn(redcap_data.get(f, "")) for f, name in _PED_BEHAVIOR_KEYS.items()
    } if is_pediatric else {}

    # Severity: highest endorsed ideation item (1-5); 6 if any behavior endorsed.
    severity = 0
    for i in range(5, 0, -1):
        if _yn(redcap_data.get(fmap["ideation"][i - 1], "")) is True:
            severity = i
            break
    behavior_endorsed = any(_yn(redcap_data.get(f, "")) is True for f in fmap["behavior"])
    if behavior_endorsed:
        severity = 6
    recent_behavior_fields = [f for f in fmap["recent_behavior"] if _yn(redcap_data.get(f, "")) is True]
    recent_behavior_endorsed = bool(recent_behavior_fields)

    # Crisis = active ideation with intent (item 4) or plan (item 5), OR
    # RECENT suicidal behavior. Lifetime-only behavior is displayed (severity 6)
    # but never alerts — see the note on SCREEN_FIELDS.
    intent = _yn(redcap_data.get(fmap["ideation"][3], "")) is True   # item 4
    plan = _yn(redcap_data.get(fmap["ideation"][4], "")) is True     # item 5
    crisis_triggered = intent or plan or recent_behavior_endorsed

    trigger_fields = []
    if intent:
        trigger_fields.append(fmap["ideation"][3])
    if plan:
        trigger_fields.append(fmap["ideation"][4])
    trigger_fields += recent_behavior_fields

    score_raw = redcap_data.get(fmap["score"], "")
    try:
        score = int(float(score_raw)) if str(score_raw).strip() else None
    except (ValueError, TypeError):
        score = None

    return {
        "type": "pediatric" if is_pediatric else ("weekly" if instrument == CSSRS_WEEKLY_INSTRUMENT else "screen"),
        "questions": questions,                 # screener/weekly display
        "ideation": ped_ideation,               # pediatric display (named keys)
        "behavior": ped_behavior,               # pediatric display (named keys)
        "severity": severity,
        "behaviorEndorsed": behavior_endorsed,
        "recentBehaviorEndorsed": recent_behavior_endorsed,
        "riskScore": score,
        "riskLevel": _nonempty(redcap_data.get(fmap["risk_level"], "")),
        "crisisTriggered": crisis_triggered,
        "crisisTriggerFields": trigger_fields,
    }


def build_cssrs_safety_alert(*, participant_id, instrument, label, severity,
                             crisis_trigger_fields, record_id, event_name, now):
    """Build the safety_alert doc for a C-SSRS crisis.

    The WEEKLY C-SSRS is written as a confirmed_danger alert (the participant
    answered a current-risk instrument affirmatively): confirmedDanger=True and
    alertType="confirmed_danger" also drive emergency-contact notification.

    The screener and pediatric versions are "cssrs_crisis". Since 7bfcce2
    (2026-10-05) EVERY alert type gets the automated participant sequence —
    SMS/push/email, triage call, then the on-call ladder if unresolved — and the
    PI confirmed on 2026-10-15 that this is the intended behavior for
    cssrs_crisis too (an earlier version of this docstring said screener alerts
    were on-call-only; that is no longer the design). What cssrs_crisis does NOT
    do is notify emergency contacts on its own: that still requires the
    participant to affirm a crisis or go unreachable (escalation_rules.js)."""
    doc = {
        "participantId": participant_id,
        "triggeredAt": now,
        "handled": False,
        "source": label,
        "severity": severity,
        "crisisTriggerFields": crisis_trigger_fields,
        "redcapRecordId": record_id,
        "redcapInstrument": instrument,
        "redcapEvent": event_name,
    }
    if instrument == CSSRS_WEEKLY_INSTRUMENT:
        doc["alertType"] = "confirmed_danger"
        doc["confirmedDanger"] = True
        doc["triggerSource"] = "cssrs_weekly"
    else:
        doc["alertType"] = "cssrs_crisis"
        doc["confirmedDanger"] = None
    return doc


def sync_cssrs_from_redcap(record_id, instrument, event_name, participant_id, db, config, logger,
                           fire_alert=True, repeat_instance=None, synced_by="redcap_trigger"):
    """Fetch C-SSRS from REDCap, transform, write to Firestore, and (when
    fire_alert) trigger a crisis alert if intent/plan/behavior is endorsed.

    fire_alert=False is used by the post-qualify BACKFILL: it syncs the data for
    display without re-firing escalations for assessments that were saved before
    the participant's app id existed. Real-time DET saves use fire_alert=True so
    a live crisis still escalates."""
    redcap_data = fetch_redcap_cssrs(record_id, instrument, event_name, config,
                                     repeat_instance=repeat_instance)
    cssrs = _transform_cssrs(redcap_data, instrument)

    cssrs["syncedAt"] = datetime.utcnow()
    cssrs["syncedBy"] = synced_by
    cssrs["redcapRecordId"] = record_id
    cssrs["redcapInstrument"] = instrument
    cssrs["redcapEvent"] = event_name
    # Which instance of a repeating event this row is (None = not repeating).
    cssrs["redcapRepeatInstance"] = _instance_of(redcap_data) or None

    participants_col = config.col("participants")
    p_ref = db.collection(participants_col).document(participant_id)

    # Historical record (timestamped audit trail)
    assess_id = f"{instrument}-{datetime.utcnow().strftime('%Y%m%d-%H%M%S')}"
    p_ref.collection("cssrs_assessments").document(assess_id).set(cssrs)
    # Latest per form, for quick access
    latest_key = {
        CSSRS_WEEKLY_INSTRUMENT: "latest_weekly",
        CSSRS_PEDIATRIC_INSTRUMENT: "latest_pediatric",
    }.get(instrument, "latest_screen")
    p_ref.collection("cssrs_assessments").document(latest_key).set(cssrs)

    logger.info(
        f"[C-SSRS] Synced {instrument} for participant {participant_id} "
        f"(severity={cssrs['severity']}, crisis={cssrs['crisisTriggered']})"
    )

    if cssrs["crisisTriggered"] and fire_alert:
        label = {
            CSSRS_WEEKLY_INSTRUMENT: "Weekly C-SSRS",
            CSSRS_PEDIATRIC_INSTRUMENT: "C-SSRS Interview (Pediatric)",
        }.get(instrument, "C-SSRS Screener")
        logger.warning(
            f"[C-SSRS CRISIS] Participant {participant_id} — crisis triggered by "
            f"{label}: {cssrs['crisisTriggerFields']}"
        )

        # Idempotent alert id: stable per record+event+instrument so re-saving the
        # SAME assessment overwrites (no duplicate alert / re-page), while a new
        # timepoint (different REDCap event) creates a new alert that re-fires
        # the onSafetyAlert trigger.
        ev = (event_name or "noevent").replace("/", "_").replace(" ", "_")
        alert_id = f"cssrs-{record_id}-{ev}-{instrument}"
        # Each instance of a repeating event is its own timepoint: a week-5
        # crisis must create a NEW alert doc (and re-fire onSafetyAlert), not
        # overwrite week 2's.
        inst = cssrs.get("redcapRepeatInstance")
        if inst:
            alert_id += f"-i{inst}"
        alert_doc = build_cssrs_safety_alert(
            participant_id=participant_id, instrument=instrument, label=label,
            severity=cssrs["severity"], crisis_trigger_fields=cssrs["crisisTriggerFields"],
            record_id=record_id, event_name=event_name, now=datetime.utcnow())
        p_ref.collection("safety_alerts").document(alert_id).set(alert_doc)
        if alert_doc.get("confirmedDanger") is True:
            logger.warning(f"[C-SSRS CRISIS] Weekly C-SSRS for {participant_id} -> FULL confirmed-danger protocol")

        # Auto-send Risk Assessment PDF to Slack (best-effort)
        try:
            from risk_assessment import auto_send_risk_pdf_if_needed
            auto_send_risk_pdf_if_needed(participant_id, db, config, logger)
        except Exception as e:
            logger.error(f"[C-SSRS] Auto-PDF failed for {participant_id}: {e}")

    return {
        "status": "cssrs_synced",
        "participant_id": participant_id,
        "instrument": instrument,
        "severity": cssrs["severity"],
        "crisis_triggered": cssrs["crisisTriggered"],
    }
