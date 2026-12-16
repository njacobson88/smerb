"""fetch_all_ordered: parallel reads, original order, failures skipped."""
import os
import sys
import threading
import time
import unittest

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from content_events import fetch_all_ordered  # noqa: E402


class FetchAllOrdered(unittest.TestCase):
    def test_order_preserved_and_parallel(self):
        items = list(range(40))
        active = {"now": 0, "peak": 0}
        lock = threading.Lock()

        def fetch(i):
            with lock:
                active["now"] += 1
                active["peak"] = max(active["peak"], active["now"])
            time.sleep(0.02 if i % 2 else 0.001)  # uneven latency
            with lock:
                active["now"] -= 1
            return i * 10

        got = list(fetch_all_ordered(items, fetch, max_workers=8))
        self.assertEqual(got, [(i, i * 10) for i in items])
        self.assertGreater(active["peak"], 1)

    def test_failures_reported_and_skipped(self):
        errors = []

        def fetch(i):
            if i in (2, 5):
                raise IOError(f"boom {i}")
            return i

        got = list(fetch_all_ordered(range(7), fetch, on_error=lambda it, e: errors.append((it, str(e))), max_workers=4))
        self.assertEqual([i for i, _ in got], [0, 1, 3, 4, 6])
        self.assertEqual(errors, [(2, "boom 2"), (5, "boom 5")])

    def test_failure_without_handler_is_silent(self):
        got = list(fetch_all_ordered([1, 2], lambda i: (_ for _ in ()).throw(ValueError()) if i == 1 else i))
        self.assertEqual(got, [(2, 2)])

    def test_empty(self):
        self.assertEqual(list(fetch_all_ordered([], lambda i: i)), [])


if __name__ == "__main__":
    unittest.main()
