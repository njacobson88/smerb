"""Helpers for the Dartmouth network gate (main.dartmouth_ip_whitelist).

Kept in a module without Firebase side effects so the tests can import them.

Why the 403 needs CORS headers (2026-12-16): the gate middleware is the
OUTERMOST layer, so its 403 never passed through CORSMiddleware and reached
the browser without Access-Control-Allow-Origin. Cross-origin, the dashboard
(socialscope-dashboard.web.app -> run.app API) could not read it, fetch()
threw, and the frontend treated EVERY thrown fetch as "Dartmouth Network
Required" — including Cloud Run's own 503 when an export ran out of memory.
With these headers the frontend can tell a real gate refusal (readable 403)
from a server failure (unreadable 5xx) and show the right message.
"""
from typing import Dict, Iterable, Mapping


def cors_headers_for(origin: str, allowed_origins: Iterable[str]) -> Dict[str, str]:
    """CORS headers for a gate-generated response, mirroring what
    CORSMiddleware (explicit origins, allow_credentials=True) would add.
    Empty when the origin is absent or not allow-listed, so a foreign origin
    still cannot read the body."""
    if not origin:
        return {}
    origin = origin.strip()
    if origin.rstrip("/") not in {o.strip().rstrip("/") for o in allowed_origins if o and o.strip()}:
        return {}
    return {
        "Access-Control-Allow-Origin": origin,
        "Access-Control-Allow-Credentials": "true",
        "Vary": "Origin",
    }


def is_cors_preflight(method: str, headers: Mapping[str, str]) -> bool:
    """A genuine CORS preflight: OPTIONS with Origin and
    Access-Control-Request-Method (exactly what CORSMiddleware short-circuits
    without touching any route). Letting these through the gate means a
    blocked browser gets a readable 403 on the real request instead of a
    failed preflight; a preflight response reveals nothing but the CORS
    policy. Plain OPTIONS without those headers stays gated."""
    if method.upper() != "OPTIONS":
        return False
    lower = {k.lower(): v for k, v in headers.items()}
    return bool(lower.get("origin")) and bool(lower.get("access-control-request-method"))
