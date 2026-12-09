# Applicant fraud-review flags: REDCap side

Status (2026-12-09): backend module written and unit-tested
(`dashboard/backend/applicant_review.py`, `applicant_review_router.py`), **not
wired into the Data Entry Trigger, not deployed, and no REDCap changes made.**
This page is the checklist for the pieces that live in REDCap, which the API
cannot create: new fields (Online Designer, draft mode, admin approval) and two
alert conditions.

Principle: software **flags and holds**; it never excludes, renames or
deletes. A hold only suppresses the automatic invitation until a coordinator
looks and clears it.

## 1. New fields (instrument: `verification`, screener event)

Add a new instrument `fraud_review` (or append to `verification`) on
`consent__screener_arm_1`. All fields are staff-only: do **not** enable them on
the survey page except `fr_ip_payload`, which must be ON the verification
survey and tagged `@HIDDEN-SURVEY`.

| field | type | notes |
|---|---|---|
| `fr_ip_payload` | text | `@HIDDEN-SURVEY`. Filled by the script in section 3. Opaque signed string. |
| `fr_ip` | text | consent-time IP (public only; private proxy addresses are not written) |
| `fr_ip_country` | text | ISO-2 |
| `fr_ip_type` | text | Residential / VPN / Hosting / TOR / … |
| `fr_phone_line_type` | text | verified (OTP) number: mobile / landline / fixedVoip / nonFixedVoip |
| `fr_phone_carrier` | text | |
| `fr_phone_country` | text | ISO-2 |
| `fr_contact_line_type` | text | contact number from the opt-in form, when it differs |
| `fr_dup_records` | text | comma-separated prior record ids sharing phone or e-mail |
| `fr_dup_other_name` | yesno | 1 = a prior record with the same phone/e-mail carries a different name |
| `fr_name_pattern` | yesno | 1 = surname is a common first name ("Jacob John") |
| `fr_review_reasons` | notes | one reason per line, written by the backend |
| `fr_review_score` | text (integer) | hard flag = 2, soft flag = 1 |
| `fr_hold` | yesno | **1 = do not invite until a coordinator clears it** |
| `fr_checked_at` | text (datetime Y-M-D H:M:S) | |
| `fr_cleared_by` | text | staff-only, typed by the coordinator when clearing a hold |
| `fr_cleared_note` | notes | why the hold was cleared or confirmed |

The backend writes only `fr_*` fields and only with `overwriteBehavior=normal`
(it never blanks a value). `fr_cleared_*` are never touched by software.

## 2. Alert conditions

The two invitation alerts (SMS invite #4 and e-mail invite #5) get one extra
clause so held applicants are not invited automatically:

```
<existing condition> and [fr_hold] <> '1'
```

Because the alerts fire at 09:00 the morning after the screener and the review
runs within seconds of the opt-in form save, the flag is in place long before
the alert is evaluated. A coordinator who clears a hold sets `fr_hold = 0`; the
alert then fires on its next schedule, or staff send the invite by hand.

Add a report **"Fraud review: held"** with `[fr_hold] = '1'` and columns
`record_id, fr_review_score, fr_review_reasons, fr_dup_records,
fr_phone_line_type, fr_ip_country, fr_ip_type, verification_timestamp`.

## 3. Survey-page snippet (descriptive field on `verification`)

Shazam is enabled in this project, so field-level HTML/JS runs. Put this in a
descriptive field placed **after** `fr_ip_payload` on the same page. It is
invisible, never blocks the survey, and gives up silently if the backend is
unreachable.

```html
<div style="display:none" id="fr-ip-probe"></div>
<script>
(function () {
  var f = document.querySelector('input[name="fr_ip_payload"]');
  if (!f || f.value) return;
  var c = new AbortController(); setTimeout(function(){ c.abort(); }, 4000);
  fetch('https://BACKEND_HOST/api/screener/ip-check', {signal: c.signal, credentials: 'omit'})
    .then(function (r) { return r.json(); })
    .then(function (j) { if (j && j.payload) { f.value = j.payload; } })
    .catch(function () {});
})();
</script>
```

`BACKEND_HOST` = the Cloud Run host in `CLAUDE.md`. The response is a signed
string; the browser never sees a verdict, so the page tells a scammer nothing.

## 4. Backend configuration (when integrating)

| env / secret | purpose |
|---|---|
| `APPLICANT_REVIEW_ENABLED` | `true` to run the review on the DET (default off) |
| `APPLICANT_REVIEW_DRY_RUN` | `true` (default) = log the verdict, write nothing to REDCap |
| `APPLICANT_REVIEW_IP_SECRET` | HMAC key for the IP payload (Secret Manager) |
| `APPLICANT_REVIEW_CORS_ORIGINS` | the REDCap origin that may call `/api/screener/ip-check` |
| `PROXYCHECK_API_KEY` | proxycheck.io free key (1,000 lookups/day) |
| `APPLICANT_REVIEW_FIRST_NAMES_FILE` | optional path to the SSA national first-name list (one name per line); the bundled seed list + roster names are used otherwise |
| `TWILIO_ACCOUNT_SID/AUTH_TOKEN` | already present; Lookup v2 line_type_intelligence ($0.008/number) |

Integration steps, in order (each is a separate reviewed change):

1. `app.include_router(applicant_review_router.router)` **and** exempt
   `/api/screener/` from the campus IP-whitelist middleware in the same commit.
2. In the DET handler, when `instrument in applicant_review.TRIGGER_INSTRUMENTS`,
   call `applicant_review.run_review(record_id, config=config)` in a background
   thread (it must never delay or fail the existing qualify / safety-plan /
   C-SSRS paths). Deploy with `ENABLED=true, DRY_RUN=true`.
3. Read a week of `[ApplicantReview] DRY-RUN` log lines against staff
   decisions; tune weights in `HARD_FLAGS` / `SOFT_FLAGS` / `NAME_PATTERN_EXEMPT`.
4. REDCap: add fields (section 1), survey snippet (section 3), report.
   Backfill `fr_*` for recent records once by calling `run_review(..., write=True)`
   per record from a staff machine, then flip `DRY_RUN=false`.
5. REDCap: add the alert clause (section 2). From here, holds suppress invites.

## 5. Scoring, as coded

| flag | kind | fires when |
|---|---|---|
| `phone_voip` | hard | verified or contact number is `nonFixedVoip` (fixedVoip is not flagged) |
| `phone_non_us` | hard | not a US-plan number (libphonenumber; PR/VI/GU count as US), or Twilio says non-US |
| `ip_non_us` | hard | consent IP outside the US |
| `ip_proxy` | hard | consent IP is VPN / proxy / Tor / hosting |
| `dup_other_name` | hard | a prior record shares the OTP phone, contact phone or canonical e-mail under a different name |
| `email_disposable` | hard | e-mail domain (or a parent domain) is on the disposable-email-domains block list bundled at `dashboard/backend/data/` (CC0, 10,829 domains, snapshot 2026-12-09) |
| `name_pattern` | soft | every surname token is a common given name and not in the exempt list (Morgan, James, Taylor, …), or the surname repeats the first name |
| `phone_mismatch` | soft | OTP phone ≠ contact phone |
| `phone_invalid` | soft | libphonenumber cannot validate the number (typo or fake) |
| `burst` | soft | 3+ other screeners started within 10 minutes |
| `dup_same_name` | soft | a prior **named** record is the same person (resubmission) |
| `email_relay` | soft | alias/forwarding relay domain (Firefox Relay, Apple Hide My Email, DuckDuckGo, SimpleLogin, addy.io); Proton/Tuta are ordinary providers and not flagged |
| (none) | listed only | a prior record with the same phone that never reached the consent page is written to `fr_dup_records` but not scored |

Dropped after replay on 2,006 records: e-mail digit count (28% of all
applicants and 22% of enrolled participants have 3+ digits; no separation).

Hold when score ≥ 2: any one hard flag, or any two soft flags. One soft flag is
report-only.

Replay over the 2,006 screener records to date (offline flags only, no phone
or IP lookups): 1049 is held by `dup_other_name` plus `phone_mismatch` the
moment its opt-in form is saved; 1048 scores 0 (it came first). 1756 trips
`name_pattern` alone, so it lands in the report but is not held; its hold would
have needed the IP or phone lookups. Roster-wide the offline rules would have
held about 1% of applicants (8 different-name phone/e-mail matches, 4 Canadian
numbers, a handful of two-soft-flag combinations) and none of the 40 enrolled
participants; `name_pattern` fired on 32 applicants and 0 enrolled.
Historical disposable-domain check (2026-12-09): 0 of 1,034 screener e-mails
matched the block list; the 75 distinct domains were gmail, yahoo, icloud,
outlook, hotmail, aol, 40 .edu domains, a few Proton addresses and one Firefox
Relay address.

## 6. IRB / privacy notes

* Phone numbers already go to Twilio for the OTP text; the line-type lookup
  sends the same number to the same vendor. IP addresses are already stored by
  REDCap's e-Consent archive; this stores one copy in a field. Both are new
  data elements in the sense of being used for eligibility review, so note
  them in the next IRB amendment (automated review flags; staff decide).
* No applicant is told which flag fired. Staff reasons live in `fr_review_reasons`.
* Retention rule unchanged: nothing is deleted or renamed by software.
