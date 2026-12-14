"""Standalone Cloud Run service for the public screener fingerprint endpoint.

Why a separate service: the dashboard API holds Firestore, REDCap, Twilio and
Graph credentials and is meant to be reachable only from the Dartmouth network
(plus signature-checked webhooks). The landing page needs ONE unauthenticated
route reachable from anywhere. Rather than punch another hole in the dashboard's
network gate, that route runs here, in a process whose environment contains
only the HMAC key and the CORS origin list. Nothing in this module imports
main.py, config.py, firebase_admin or google.cloud.

Run locally:   APPLICANT_REVIEW_IP_SECRET=<32+ chars> uvicorn screener_service:app --port 8081
Deploy:        scripts/deploy_screener_service.sh   (separate Cloud Run service)

Env:
  APPLICANT_REVIEW_IP_SECRET      HMAC key (Secret Manager). REQUIRED; refuses to start without it.
  APPLICANT_REVIEW_CORS_ORIGINS   comma-separated exact origins of the landing page(s)
  SCREENER_RATE_LIMIT             slowapi string, default "30/minute" per client IP
"""
import logging
import os

from fastapi import FastAPI, Request
from fastapi.responses import JSONResponse
from slowapi import Limiter
from slowapi.errors import RateLimitExceeded

import applicant_review_router as rr

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")
log = logging.getLogger("screener_service")

if len(os.getenv("APPLICANT_REVIEW_IP_SECRET", "")) < 32:
    raise RuntimeError("APPLICANT_REVIEW_IP_SECRET missing or shorter than 32 chars; refusing to start")

RATE_LIMIT = os.getenv("SCREENER_RATE_LIMIT", "30/minute")

# Rate-limit by the REAL client address (last X-Forwarded-For hop). slowapi's
# default get_remote_address keys on request.client.host, which behind Cloud
# Run is Google's front end, so every caller would share one bucket.
limiter = Limiter(key_func=rr.caller_address)

app = FastAPI(title="SocialScope screener check", docs_url=None, redoc_url=None, openapi_url=None)
app.state.limiter = limiter

ROUTES = {"/api/screener/ip-check", "/api/screener/healthz"}


@app.exception_handler(RateLimitExceeded)
async def _rate_limited(request: Request, exc: RateLimitExceeded):
    return JSONResponse({"error": "rate_limited"}, status_code=429, headers={"Cache-Control": "no-store"})


@app.middleware("http")
async def _harden(request: Request, call_next):
    # Two routes exist; anything else is 404 before any handler runs, and only
    # GET/OPTIONS are accepted. Every response gets the no-store/nosniff headers.
    if request.url.path not in ROUTES:
        return JSONResponse({"error": "not_found"}, status_code=404)
    if request.method not in ("GET", "OPTIONS"):
        return JSONResponse({"error": "method_not_allowed"}, status_code=405, headers={"Allow": "GET, OPTIONS"})
    resp = await call_next(request)
    resp.headers.setdefault("Cache-Control", "no-store")
    resp.headers.setdefault("X-Content-Type-Options", "nosniff")
    resp.headers.setdefault("Referrer-Policy", "no-referrer")
    return resp


@app.get("/api/screener/healthz")   # not /healthz: the run.app frontend answers that path itself (404)
async def healthz():
    return {"ok": True}


@app.options("/api/screener/ip-check")
async def ip_check_preflight(request: Request):
    return await rr.ip_check_preflight(request)


@app.get("/api/screener/ip-check")
@limiter.limit(RATE_LIMIT)
async def ip_check(request: Request):
    return await rr.ip_check(request)


log.info("screener service up; origins=%d; limit=%s", len(rr.ALLOWED_ORIGINS), RATE_LIMIT)
