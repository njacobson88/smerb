"""Public endpoint that fingerprints the applicant's connection for the fraud
review: GET /api/screener/ip-check.

Who calls it: the recruitment landing page, from the applicant's browser, right
before it sends them to the REDCap screener. It returns one signed, opaque
string that the page appends to the survey link as ?fr_ip_payload=…; the
backend later verifies the signature at Data Entry Trigger time and runs the
IP reputation lookup THEN, server to server.

Threat model (reviewed 2026-12-11, PI asked for extra care because this is the
only public, unauthenticated route in the study's stack besides webhooks):

  * It runs in its OWN Cloud Run service (screener_service.py), with no
    Firestore, REDCap, Twilio or Graph credentials in its environment. The
    only secret it holds is the HMAC key. Compromise of this process exposes
    nothing about participants.
  * It returns facts about the caller's own connection only, and NO verdict.
    The payload is signed, not encrypted, so anything in it is readable by the
    applicant; therefore country / proxy / risk are NOT computed here. (An
    earlier draft did the lookup here, which would have told a scammer which
    exit node passed.) Doing the lookup at DET time also keeps the third-party
    quota unreachable from the public internet.
  * The IP is the LAST X-Forwarded-For hop (the one Google's front end appends),
    never the first (client-supplied).
  * Inputs are bounded (PAYLOAD_MAX_LEN), never reflected into HTML, never
    logged. GET and OPTIONS only. CORS allows exactly the configured origins,
    without credentials. Per-IP rate limit. Stateless: writes nothing anywhere.
  * Forging: without the key a client cannot mint a payload. Replaying one's own
    payload onto several records only creates fingerprint/IP duplicates, which
    is itself a flag.
"""
import hashlib
import logging
import os
import time
from typing import Optional

from fastapi import APIRouter, Request
from fastapi.responses import JSONResponse

import applicant_review as ar

router = APIRouter(prefix="/api/screener", tags=["screener"])

# Exact origins (scheme + host[:port]) allowed to read the response. Comma-separated.
# Empty = no browser may read it (the request still succeeds server-side).
ALLOWED_ORIGINS = frozenset(o.strip().rstrip("/") for o in os.getenv("APPLICANT_REVIEW_CORS_ORIGINS", "").split(",") if o.strip())


def caller_address(request: Request) -> str:
    """Cloud Run's front end APPENDS the connecting peer to X-Forwarded-For, so
    the LAST entry is the address Google saw. Earlier entries are whatever the
    caller chose to send and must never be trusted (the dashboard's own gate
    was found reading the first hop on 2026-12-11; see docs)."""
    fwd = request.headers.get("X-Forwarded-For", "")
    parts = [p.strip() for p in fwd.split(",") if p.strip()]
    if parts:
        return parts[-1]
    return request.client.host if request.client else ""


log = logging.getLogger("screener_service.cors")


def _cors(resp: JSONResponse, origin: str) -> JSONResponse:
    if origin and origin.rstrip("/") in ALLOWED_ORIGINS:
        resp.headers["Access-Control-Allow-Origin"] = origin
        resp.headers["Vary"] = "Origin"
    elif origin:
        # The landing-page maintainer could not tell us their origin and Cloud
        # Run's request log carries no Referer from that page (2026-12-16), so
        # record the refused origin here. It is a site name, never a person.
        log.warning("origin not allow-listed: %s", origin.strip()[:200])
    resp.headers["Cache-Control"] = "no-store"
    resp.headers["X-Content-Type-Options"] = "nosniff"
    return resp


def build_payload(ip: str, params, now: Optional[int] = None) -> dict:
    """Pure: the signed document. Browser values are truncated; the
    fingerprint is computed server-side from them when the page sends none."""
    data = {"ip": ip, "t": int(now if now is not None else time.time())}
    for key, max_len in ar.PAYLOAD_MAX_LEN.items():
        v = (params.get(key) or "").strip()
        if v:
            data[key] = v[:max_len]
    if "fp" not in data and any(k in data for k in ("tz", "lang", "ua", "scr")):
        raw = "|".join(data.get(k, "") for k in ("tz", "lang", "ua", "scr"))
        data["fp"] = hashlib.sha256(raw.encode()).hexdigest()
    return data


@router.options("/ip-check")
async def ip_check_preflight(request: Request):
    resp = JSONResponse({})
    resp.headers["Access-Control-Allow-Methods"] = "GET, OPTIONS"
    resp.headers["Access-Control-Allow-Headers"] = "Content-Type"
    resp.headers["Access-Control-Max-Age"] = "600"
    return _cors(resp, request.headers.get("Origin", ""))


@router.get("/ip-check")
async def ip_check(request: Request):
    """{"payload": "<base64url(json).hmac>"} describing the caller's own
    connection. No verdict, no lookup, no state."""
    data = build_payload(caller_address(request), request.query_params)
    return _cors(JSONResponse({"payload": ar.sign_ip_payload(data)}), request.headers.get("Origin", ""))
