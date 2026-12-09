"""Consent-time IP + browser check, called from the recruitment landing page
(or from a script on the REDCap verification survey).

NOT WIRED IN: main.py does not include this router yet. When it does, two
things must happen at the same time: `app.include_router(router)` and the
campus IP-whitelist middleware must exempt `/api/screener/` (applicants are
never on the campus network). Nothing here needs dashboard auth: the only
data it returns is about the caller's own connection, signed so the applicant
cannot forge it into the hidden REDCap field.

Flow: a descriptive field on the verification survey runs the snippet in
docs/applicant_review_redcap.md, which fetches this endpoint and stores the
`payload` string into the hidden field fr_ip_payload. evaluate_record() later
verifies the signature and reads ip/country/type from it, so no second
lookup is needed at DET time.
"""
import hashlib
import os
import time

from fastapi import APIRouter, Request
from fastapi.responses import JSONResponse

import applicant_review as ar

router = APIRouter(prefix="/api/screener", tags=["screener"])

# The survey is served by the institution's REDCap host; the browser calls us
# cross-origin, so the host must be allow-listed here (env var, comma-separated).
ALLOWED_ORIGINS = {o.strip() for o in os.getenv("APPLICANT_REVIEW_CORS_ORIGINS", "").split(",") if o.strip()}


def caller_address(request: Request) -> str:
    """Cloud Run appends the connecting peer to X-Forwarded-For, so the LAST
    entry is the address Google actually saw; earlier entries are whatever the
    caller chose to send and must not be trusted."""
    fwd = request.headers.get("X-Forwarded-For", "")
    if fwd:
        parts = [p.strip() for p in fwd.split(",") if p.strip()]
        if parts:
            return parts[-1]
    return request.client.host if request.client else ""


def _cors(resp: JSONResponse, origin: str) -> JSONResponse:
    if origin in ALLOWED_ORIGINS:
        resp.headers["Access-Control-Allow-Origin"] = origin
        resp.headers["Vary"] = "Origin"
    resp.headers["Cache-Control"] = "no-store"
    return resp


@router.options("/ip-check")
async def ip_check_preflight(request: Request):
    resp = JSONResponse({})
    resp.headers["Access-Control-Allow-Methods"] = "GET, OPTIONS"
    resp.headers["Access-Control-Allow-Headers"] = "Content-Type"
    return _cors(resp, request.headers.get("Origin", ""))


@router.get("/ip-check")
async def ip_check(request: Request):
    """Return a signed, compact description of the caller's address.
    Never fails the survey: on any lookup error the payload still carries the
    IP so staff can look it up by hand."""
    origin = request.headers.get("Origin", "")
    ip = caller_address(request)
    data = {"ip": ip, "t": int(time.time())}
    # Optional browser values from the landing page (see docs §3c). Truncated,
    # and the fingerprint is computed here from them when the page sends none,
    # so a page that only forwards raw values still yields a comparable hash.
    q = request.query_params
    for key, max_len in ar.PAYLOAD_MAX_LEN.items():
        v = (q.get(key) or "").strip()
        if v:
            data[key] = v[:max_len]
    if "fp" not in data and any(k in data for k in ("tz", "lang", "ua", "scr")):
        raw = "|".join(data.get(k, "") for k in ("tz", "lang", "ua", "scr"))
        data["fp"] = hashlib.sha256(raw.encode()).hexdigest()
    if ip and not ar.is_private_ip(ip):
        intel = ar.proxycheck_ip(ip, os.getenv("PROXYCHECK_API_KEY", ""))
        if not intel.get("error"):
            data.update(country=intel.get("country"), proxy=bool(intel.get("proxy")),
                        type=intel.get("type"), risk=intel.get("risk"))
        else:
            data["error"] = intel["error"]
    # The applicant sees only the opaque string; the browser never gets the
    # verdict, so nothing on the page tells a scammer which flag they tripped.
    return _cors(JSONResponse({"payload": ar.sign_ip_payload(data)}), origin)
