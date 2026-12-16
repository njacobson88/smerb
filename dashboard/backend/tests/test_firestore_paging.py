"""iter_pages: bounded-RPC paging over a Firestore query (fake query object)."""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from firestore_paging import iter_pages  # noqa: E402


class FakeQuery:
    """Mimics the chainable subset of google.cloud.firestore_v1.Query used by
    iter_pages: limit(), start_after(snapshot), stream(). Documents are the
    ints 0..n-1 in order; a snapshot is just the int."""

    def __init__(self, docs, calls, limit=None, after=None):
        self._docs = docs
        self._calls = calls
        self._limit = limit
        self._after = after

    def limit(self, n):
        return FakeQuery(self._docs, self._calls, n, self._after)

    def start_after(self, snapshot):
        return FakeQuery(self._docs, self._calls, self._limit, snapshot)

    def stream(self):
        start = 0 if self._after is None else self._docs.index(self._after) + 1
        out = self._docs[start:start + self._limit]
        self._calls.append((self._after, self._limit, len(out)))
        return iter(out)


class IterPages(unittest.TestCase):
    def run_case(self, n, page):
        calls = []
        got = list(iter_pages(FakeQuery(list(range(n)), calls), page_size=page))
        self.assertEqual(got, list(range(n)))
        return calls

    def test_exact_multiple_of_page_size(self):
        calls = self.run_case(1000, 500)
        # 2 full pages, then one more (empty) call to learn the end
        self.assertEqual([c[2] for c in calls], [500, 500, 0])
        self.assertEqual([c[0] for c in calls], [None, 499, 999])

    def test_partial_last_page_stops_without_extra_call(self):
        calls = self.run_case(1234, 500)
        self.assertEqual([c[2] for c in calls], [500, 500, 234])

    def test_fewer_than_one_page(self):
        calls = self.run_case(7, 500)
        self.assertEqual(calls, [(None, 500, 7)])

    def test_empty_collection(self):
        calls = self.run_case(0, 500)
        self.assertEqual(calls, [(None, 500, 0)])

    def test_every_rpc_is_bounded(self):
        calls = self.run_case(5000, 250)
        self.assertTrue(all(c[1] == 250 and c[2] <= 250 for c in calls))
        self.assertEqual(len(calls), 21)

    def test_page_size_one(self):
        self.run_case(3, 1)

    def test_rejects_bad_page_size(self):
        with self.assertRaises(ValueError):
            list(iter_pages(FakeQuery([], []), page_size=0))


if __name__ == "__main__":
    unittest.main()
