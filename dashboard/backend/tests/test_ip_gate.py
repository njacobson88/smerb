"""The Dartmouth network gate: allow-list membership incl. IPv6, and the
X-Forwarded-For hop rule (last hop = what Google saw; first hop = client-supplied)."""
import os
import sys
import unittest
from ipaddress import ip_address, ip_network

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import config  # noqa: E402
import network_gate  # noqa: E402


def allowed(ip):
    return any(ip_address(ip) in ip_network(c, strict=False) for c in config.DARTMOUTH_IP_RANGES)


class FakeReq:
    def __init__(self, xff=None, host="35.1.2.3"):
        self.headers = {"X-Forwarded-For": xff} if xff is not None else {}
        self.client = type("C", (), {"host": host})()


def last_hop(request):
    """Mirror of main.real_client_ip (main.py cannot be imported in tests: it
    initialises Firebase at import)."""
    fwd = request.headers.get("X-Forwarded-For", "")
    hops = [h.strip() for h in fwd.split(",") if h.strip()]
    return hops[-1] if hops else (request.client.host if request.client else "")


class Ranges(unittest.TestCase):
    def test_ipv4_campus_and_vpn(self):
        self.assertTrue(allowed("129.170.41.177"))
        self.assertTrue(allowed("76.23.200.1"))
        self.assertFalse(allowed("8.8.8.8"))

    def test_ipv6_campus(self):
        self.assertTrue(allowed("2604:5f00:3:1:6987:189a:8e75:f5"))
        self.assertFalse(allowed("2001:4860:4860::8888"))

    def test_ranges_parse(self):
        for c in config.DARTMOUTH_IP_RANGES:
            ip_network(c, strict=False)


class ForwardedFor(unittest.TestCase):
    def test_last_hop_wins(self):
        self.assertEqual(last_hop(FakeReq("129.170.1.1, 198.51.100.7")), "198.51.100.7")
        self.assertEqual(last_hop(FakeReq("198.51.100.7")), "198.51.100.7")
        self.assertEqual(last_hop(FakeReq(None)), "35.1.2.3")
        self.assertEqual(last_hop(FakeReq(" , ")), "35.1.2.3")

    def test_spoofed_first_hop_is_not_allowed(self):
        self.assertFalse(allowed(last_hop(FakeReq("129.170.1.1, 8.8.8.8"))))


class GateCors(unittest.TestCase):
    """The gate's 403 must be readable by the dashboard origin and by nobody
    else; genuine preflights pass to CORSMiddleware, other OPTIONS stay gated."""
    ALLOWED = ["https://socialscope-dashboard.web.app", "http://localhost:3000"]

    def test_allowed_origin_gets_headers(self):
        h = network_gate.cors_headers_for("https://socialscope-dashboard.web.app", self.ALLOWED)
        self.assertEqual(h["Access-Control-Allow-Origin"], "https://socialscope-dashboard.web.app")
        self.assertEqual(h["Access-Control-Allow-Credentials"], "true")
        self.assertEqual(h["Vary"], "Origin")

    def test_foreign_or_missing_origin_gets_nothing(self):
        self.assertEqual(network_gate.cors_headers_for("https://evil.example", self.ALLOWED), {})
        self.assertEqual(network_gate.cors_headers_for("", self.ALLOWED), {})
        self.assertEqual(network_gate.cors_headers_for("https://socialscope-dashboard.web.app", []), {})
        # no wildcard, no prefix/suffix matching
        self.assertEqual(network_gate.cors_headers_for("https://socialscope-dashboard.web.app.evil.example", self.ALLOWED), {})
        self.assertEqual(network_gate.cors_headers_for("https://xsocialscope-dashboard.web.app", self.ALLOWED), {})

    def test_default_config_origins_include_the_dashboard(self):
        self.assertTrue(network_gate.cors_headers_for("https://socialscope-dashboard.web.app", config.get_cors_origins()))

    def test_preflight_detection(self):
        pre = {"Origin": "https://socialscope-dashboard.web.app", "Access-Control-Request-Method": "GET"}
        self.assertTrue(network_gate.is_cors_preflight("OPTIONS", pre))
        self.assertTrue(network_gate.is_cors_preflight("options", {k.lower(): v for k, v in pre.items()}))
        self.assertFalse(network_gate.is_cors_preflight("GET", pre))
        self.assertFalse(network_gate.is_cors_preflight("OPTIONS", {"Origin": "https://x"}))
        self.assertFalse(network_gate.is_cors_preflight("OPTIONS", {}))


if __name__ == "__main__":
    unittest.main()
