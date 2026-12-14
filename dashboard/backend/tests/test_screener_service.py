"""Security properties of the public screener endpoint (PI asked for extra care
before opening anything to the internet, 2026-12-11). Runs the standalone
service in a test client: no network, no credentials."""
import importlib
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from fastapi.testclient import TestClient  # noqa: E402

SECRET = "unit-test-secret-at-least-32-characters-long"
ORIGIN = "https://landing.example.org"


def make_client(limit="30/minute"):
    os.environ["APPLICANT_REVIEW_IP_SECRET"] = SECRET
    os.environ["APPLICANT_REVIEW_CORS_ORIGINS"] = f"{ORIGIN}, https://staging.example.org/"
    os.environ["SCREENER_RATE_LIMIT"] = limit
    import applicant_review as ar
    import applicant_review_router as rr
    import screener_service as svc
    importlib.reload(ar); importlib.reload(rr); importlib.reload(svc)
    return TestClient(svc.app), ar


class Startup(unittest.TestCase):
    def test_refuses_to_start_without_secret(self):
        os.environ["APPLICANT_REVIEW_IP_SECRET"] = "short"
        import screener_service as svc
        with self.assertRaises(RuntimeError):
            importlib.reload(svc)
        os.environ["APPLICANT_REVIEW_IP_SECRET"] = SECRET
        importlib.reload(svc)


class Surface(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.c, cls.ar = make_client()

    def test_only_two_routes_exist(self):
        for path in ("/", "/api", "/api/participants", "/api/screener", "/api/screener/other", "/docs", "/openapi.json", "/health"):
            self.assertEqual(self.c.get(path).status_code, 404, path)
        self.assertEqual(self.c.get("/api/screener/healthz").status_code, 200)

    def test_only_get_and_options(self):
        for m in ("post", "put", "delete", "patch"):
            r = getattr(self.c, m)("/api/screener/ip-check")
            self.assertEqual(r.status_code, 405, m)
            self.assertEqual(r.headers["Allow"], "GET, OPTIONS")

    def test_payload_has_no_verdict_and_no_lookup(self):
        r = self.c.get("/api/screener/ip-check", params={"tz": "America/New_York|300", "ua": "UA", "lang": "en-US", "scr": "1x1x1"},
                       headers={"X-Forwarded-For": "203.0.113.5"})
        self.assertEqual(r.status_code, 200)
        body = r.json()
        self.assertEqual(list(body), ["payload"])
        data = self.ar.verify_ip_payload(body["payload"], SECRET, max_age_hours=None)
        self.assertEqual(sorted(data), ["fp", "ip", "lang", "scr", "t", "tz", "ua"])
        for leaked in ("country", "proxy", "type", "risk", "error"):
            self.assertNotIn(leaked, data)
        self.assertEqual(data["ip"], "203.0.113.5")
        self.assertEqual(len(data["fp"]), 64)

    def test_uses_last_forwarded_hop_not_client_supplied_first(self):
        r = self.c.get("/api/screener/ip-check", headers={"X-Forwarded-For": "129.170.1.1, 198.51.100.7"})
        self.assertEqual(self.ar.verify_ip_payload(r.json()["payload"], SECRET, max_age_hours=None)["ip"], "198.51.100.7")

    def test_inputs_truncated_and_not_reflected(self):
        big = "A" * 5000 + "<script>alert(1)</script>"
        r = self.c.get("/api/screener/ip-check", params={"ua": big, "tz": big, "lang": big, "scr": big, "src": big, "fp": big, "junk": big})
        self.assertEqual(r.status_code, 200)
        self.assertNotIn("<script>", r.text)
        d = self.ar.verify_ip_payload(r.json()["payload"], SECRET, max_age_hours=None)
        self.assertEqual(len(d["ua"]), 250)
        self.assertEqual(len(d["tz"]), 60)
        self.assertEqual(len(d["src"]), 120)
        self.assertNotIn("junk", d)
        self.assertEqual(r.headers["content-type"].split(";")[0], "application/json")

    def test_cors_exact_origin_only_no_credentials(self):
        ok = self.c.get("/api/screener/ip-check", headers={"Origin": ORIGIN})
        self.assertEqual(ok.headers.get("access-control-allow-origin"), ORIGIN)
        self.assertEqual(ok.headers.get("vary"), "Origin")
        self.assertIsNone(ok.headers.get("access-control-allow-credentials"))
        trailing = self.c.get("/api/screener/ip-check", headers={"Origin": "https://staging.example.org"})
        self.assertEqual(trailing.headers.get("access-control-allow-origin"), "https://staging.example.org")
        for bad in ("https://evil.example.org", "http://landing.example.org", "https://landing.example.org.evil.net",
                    "https://sub.landing.example.org", "null", ""):
            r = self.c.get("/api/screener/ip-check", headers={"Origin": bad} if bad else {})
            self.assertIsNone(r.headers.get("access-control-allow-origin"), bad)
        pre = self.c.options("/api/screener/ip-check", headers={"Origin": ORIGIN})
        self.assertEqual(pre.headers.get("access-control-allow-methods"), "GET, OPTIONS")
        self.assertEqual(pre.headers.get("access-control-allow-origin"), ORIGIN)

    def test_security_headers(self):
        r = self.c.get("/api/screener/ip-check")
        self.assertEqual(r.headers.get("cache-control"), "no-store")
        self.assertEqual(r.headers.get("x-content-type-options"), "nosniff")
        self.assertEqual(r.headers.get("referrer-policy"), "no-referrer")

    def test_forged_payload_rejected_downstream(self):
        r = self.c.get("/api/screener/ip-check")
        payload = r.json()["payload"]
        self.assertIsNone(self.ar.verify_ip_payload(payload, "some-other-key", max_age_hours=None))
        self.assertIsNone(self.ar.verify_ip_payload(payload[:-1] + ("0" if payload[-1] != "0" else "1"), SECRET, max_age_hours=None))


class RateLimit(unittest.TestCase):
    def test_per_client_limit(self):
        c, _ = make_client(limit="3/minute")
        hdr = {"X-Forwarded-For": "198.51.100.9"}
        codes = [c.get("/api/screener/ip-check", headers=hdr).status_code for _ in range(5)]
        self.assertEqual(codes, [200, 200, 200, 429, 429])
        # a different client address is not affected
        self.assertEqual(c.get("/api/screener/ip-check", headers={"X-Forwarded-For": "198.51.100.10"}).status_code, 200)
        # spoofing the FIRST hop does not escape the bucket
        self.assertEqual(c.get("/api/screener/ip-check", headers={"X-Forwarded-For": "1.2.3.4, 198.51.100.9"}).status_code, 429)
        make_client()  # restore default for other test classes


if __name__ == "__main__":
    unittest.main()
