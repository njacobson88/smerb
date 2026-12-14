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
| `fr_tz` | text | `@HIDDEN-SURVEY`. Browser IANA zone + UTC offset, written by the script in 3b |
| `fr_lang` | text | `@HIDDEN-SURVEY`. Browser language |
| `fr_ua` | text | `@HIDDEN-SURVEY`. User agent, truncated to 250 chars |
| `fr_screen` | text | `@HIDDEN-SURVEY`. width x height x pixel ratio |
| `fr_fingerprint` | text | `@HIDDEN-SURVEY`. SHA-256 of the browser values, computed in the browser |
| `fr_tz_non_us` | yesno | 1 = browser clock outside the US. Backend writes it; REDCap can also derive it with `@CALCTEXT` if wanted in alerts before integration |
| `fr_fp_records` | text | prior record ids with the same browser fingerprint |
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

### 3b. Browser-signal snippet (needs no backend)

Second descriptive field on the same page, after the five hidden `fr_tz` …
`fr_fingerprint` fields. Everything it records is already exposed to any web
page; it only files it with the record.

```html
<script>
(function () {
  function set(n, v) { var f = document.querySelector('input[name="' + n + '"]'); if (f && !f.value) f.value = v; }
  var tz = ((Intl.DateTimeFormat().resolvedOptions().timeZone) || '') + ' ' + new Date().getTimezoneOffset();
  var lang = navigator.language || '';
  var ua = navigator.userAgent || '';
  var scr = screen.width + 'x' + screen.height + 'x' + (window.devicePixelRatio || 1);
  set('fr_tz', tz); set('fr_lang', lang); set('fr_ua', ua.slice(0, 250)); set('fr_screen', scr);
  var raw = [tz, lang, ua, scr, navigator.hardwareConcurrency || '', navigator.maxTouchPoints || ''].join('|');
  if (window.crypto && crypto.subtle) {
    crypto.subtle.digest('SHA-256', new TextEncoder().encode(raw)).then(function (h) {
      set('fr_fingerprint', Array.from(new Uint8Array(h)).map(function (b) { return b.toString(16).padStart(2, '0'); }).join(''));
    });
  }
})();
</script>
```

Use `@HIDDEN-SURVEY`, not `@HIDDEN`: the former hides the row but keeps the
input in the form, which the script needs.

### 3c. Landing-page capture (preferred; replaces 3 and 3b)

All recruitment ads point at the study landing page, and the landing page
links to the REDCap public survey. Doing the capture there means **no script
inside REDCap at all** and **one hidden field** instead of six: the page asks
our endpoint for a signed payload that carries the IP verdict and the browser
values together, then appends it to the survey link as a prefill parameter.

What the landing page does, on the click of the "Start screener" button (or
on page load, so the link is ready):

```js
// 1. collect browser values (all already visible to any web page)
const tz   = (Intl.DateTimeFormat().resolvedOptions().timeZone || '') + ' ' + new Date().getTimezoneOffset();
const lang = navigator.language || '';
const ua   = (navigator.userAgent || '').slice(0, 250);
const scr  = `${screen.width}x${screen.height}x${window.devicePixelRatio || 1}`;
const src  = location.search.slice(1, 121);           // fbclid / utm_* from the ad link, verbatim

// 2. ask the study backend for one signed token (GET, no cookies, 4 s timeout)
const qs = new URLSearchParams({ tz, lang, ua, scr, src });
const ctl = new AbortController(); setTimeout(() => ctl.abort(), 4000);
let payload = '';
try {
  const r = await fetch(`https://SCREENER_CHECK_HOST/api/screener/ip-check?${qs}`, { signal: ctl.signal, credentials: 'omit' });
  payload = (await r.json()).payload || '';
} catch (_) { /* never block the applicant */ }

// 3. send them to REDCap with the token prefilled into the hidden field
const survey = new URL('https://REDCAP_PUBLIC_SURVEY_URL');   // the existing public link, with its s= hash
if (payload) survey.searchParams.set('fr_ip_payload', payload);
location.href = survey.toString();
```

Contract of `GET /api/screener/ip-check`:

| query param | max | meaning |
|---|---|---|
| `tz` | 60 | IANA zone + UTC offset minutes |
| `lang` | 20 | `navigator.language` |
| `ua` | 250 | user agent |
| `scr` | 30 | width x height x pixel ratio |
| `fp` | 64 | optional client-side SHA-256; computed server-side from tz/lang/ua/scr when absent |
| `src` | 120 | the ad query string (fbclid, utm_*) for per-ad-set fraud rates |

Response: `{"payload": "<base64url json>.<hmac>"}`, about 300 characters. It
carries only connection facts (IP as seen by Google, plus the browser values);
country/proxy are looked up later, server side, so nothing in it tells the
applicant how they were judged. The endpoint lives on its own Cloud Run
service (§3d), so `BACKEND_HOST` here is the screener-check service's host. CORS is allowed for the origins in `APPLICANT_REVIEW_CORS_ORIGINS`,
which must include the landing page's origin.

REDCap side with this option: only `fr_ip_payload` (text, `@HIDDEN-SURVEY`,
on the **first page** of the `verification` survey, since URL prefill applies
to the first page of the first survey) plus the staff-only review fields. The
backend copies tz/lang/ua/screen/fingerprint out of the payload into the
`fr_tz` … `fr_fingerprint` fields if they exist, so reports still work, but
they are optional.

Caveats: an applicant who reaches REDCap without passing through the landing
page has no payload, which the module treats as unknown, not as a flag; so
every ad and QR code must point at the landing page. The payload is signed,
so editing the URL by hand invalidates it rather than forging it.

**Deployment status (2026-12-14):** the screener-check service is LIVE as Cloud Run
service `socialscope-screener-check` at
`https://socialscope-screener-check-436153481478.us-central1.run.app`
(`/api/screener/ip-check`, `/api/screener/healthz`). All post-deploy checks in
`scripts/deploy_screener_service.sh` passed. CORS currently allows only the
dashboard origin as a placeholder; add the landing-page origin with
`gcloud run services update socialscope-screener-check --region us-central1
--update-env-vars APPLICANT_REVIEW_CORS_ORIGINS=<origin1>,<origin2>`. The dashboard
API does not yet mount `APPLICANT_REVIEW_IP_SECRET`; that is step 2 of the
integration order (needed only when the DET review is enabled).


## 3d. Security review of the public endpoint (2026-12-11)

The PI asked for extra care before opening anything to the internet. Findings
and the resulting design:

1. **Separate service, not a hole in the dashboard gate.** The endpoint runs
   as its own Cloud Run service (`screener_service.py`, `Dockerfile.screener`,
   `scripts/deploy_screener_service.sh`), with no Firestore, REDCap, Twilio or
   Graph credentials in its environment. The dashboard API's whitelist
   middleware is NOT modified. Compromise of the public process exposes
   nothing about participants.
2. **No verdict leaves the server.** The payload is signed, not encrypted, so
   an applicant can base64-decode it. An earlier draft put country/proxy/risk
   in it, which would have told a scammer which exit node passed. The endpoint
   now records only the connection facts (IP, time zone, language, UA, screen,
   fingerprint, ad source); the reputation lookup runs at DET time, server to
   server, so the third-party quota is also unreachable from the internet.
3. **Real client address = LAST X-Forwarded-For hop** (Google's front end
   appends it). The first hop is client-supplied. Rate limiting keys on the same
   address, so spoofing the first hop neither escapes the bucket nor forges the IP.
4. **Surface:** exactly two routes (`/api/screener/healthz`, `/api/screener/ip-check`; Google Frontend swallows a bare `/healthz` on run.app),
   GET/OPTIONS only (405 otherwise), no docs/openapi, 404 for everything else
   before any handler runs. Inputs truncated to fixed lengths, never reflected,
   never logged by the app (Cloud Run request logs still record the query
   string; the values are not PII). `Cache-Control: no-store`, `nosniff`,
   `Referrer-Policy: no-referrer`.
5. **CORS:** exact-origin allow-list, no wildcard (the deploy script refuses
   one), no credentials. Any other origin gets no header, so its page cannot
   read the response (the request still completes; it is harmless).
6. **Rate limit** 30/minute per client address; `--max-instances=3`,
   256 Mi, 10 s timeout cap the cost of a flood. Stateless: writes nothing.
7. **Forging / replay:** without the 48-byte key a payload cannot be minted;
   the service refuses to start if the key is shorter than 32 chars. Replaying
   one's own payload onto several records only creates fingerprint/IP
   duplicates, which is itself a flag.
8. Unit tests: `tests/test_screener_service.py` (10) cover each property above.

**Pre-existing findings in the dashboard API** (found while reviewing; not
changed yet, PI to decide):

- The Dartmouth gate reads the FIRST X-Forwarded-For hop. A request with
  `X-Forwarded-For: 129.170.1.1` passes the gate from anywhere (verified
  2026-12-11: spoofed request reached the auth layer and got 401 instead of
  403). Every data route still requires a Firebase login, so this is a
  defense-in-depth failure, not a data exposure; but `/api/admin/init` relies
  on the gate alone (it only acts when `dashboard_users` is empty, which it is
  not) and the debug routes rely on gate + dev-mode flag. Fix: use the last hop.
- The gate has no IPv6 ranges. Dartmouth owns `2604:5f00::/32` (ARIN
  DART-NET) and Cloud Run is dual-stack, so a browser that connects over IPv6
  from campus or VPN is refused. This is the intermittent "Dartmouth Network
  Required" the PI saw on VPN on 2026-12-11. Fix: add that prefix.
- `REDCAP_DET_SECRET` was NOT set in production. Fixed 2026-12-11: secret
  `redcap-det-secret` in Secret Manager, appended as `?secret=` to the DET URL
  in REDCap Project Setup first, then mounted on the dashboard API (rev 00167).
  Verified: trigger-shaped POSTs with no/wrong/absent-project secret → 403
  "Invalid secret"; with the secret → normal "ignored" response.
- The first-hop / IPv6 gate problems were fixed the same day (rev 00166) and
  verified from an outside address (Cloud Shell): 403 with and without forged
  first hops; campus IPv6 passes.
- Two `/api/admin/...` routes (`conference-config`, `safety-plan/sync/{id}`)
  require a login but not the admin role. Secret comparisons are not
  constant-time. Scheduler secret check has no "is it set" guard.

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

1. Create the `applicant-review-ip-secret` in Secret Manager, deploy the
   separate service with `scripts/deploy_screener_service.sh "<landing origin>"`,
   run the post-deploy checks it prints, give the landing-page developer the new
   service URL (NOT the dashboard API URL). The dashboard API is untouched
   except for receiving the same secret via `--update-secrets` so it can verify
   payloads at DET time.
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
| `tz_non_us` | hard | browser clock set to a zone outside the US and its territories (explicit tzdata allow-list; UTC/Etc = unknown, not flagged) |
| `tz_ip_mismatch` | hard | US IP but non-US browser clock: the VPN tell |
| `fingerprint_other_name` | hard | a prior record was filled from the same browser under a different name |
| `email_disposable` | hard | e-mail domain (or a parent domain) is on the disposable-email-domains block list bundled at `dashboard/backend/data/` (CC0, 10,829 domains, snapshot 2026-12-09) |
| `name_pattern` | soft | every surname token is a common given name and not in the exempt list (Morgan, James, Taylor, …), or the surname repeats the first name |
| `phone_mismatch` | soft | OTP phone ≠ contact phone |
| `phone_invalid` | soft | libphonenumber cannot validate the number (typo or fake) |
| `burst` | soft | 3+ other screeners started within 10 minutes |
| `dup_same_name` | soft | a prior **named** record is the same person (resubmission) |
| `lang_non_en` | soft | browser language is not English |
| `device_mismatch` | soft | user agent is a desktop browser, or contradicts the declared iPhone/Android |
| `fingerprint_same_name` | soft | same browser and same name on a prior record (resubmission) |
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
