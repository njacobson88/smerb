"""Page through a Firestore query in bounded RPCs.

Why (2026-12-16): the export endpoints streamed a participant's whole
`events` subcollection with one `query.stream()`. For the largest
participants (939703009: tens of thousands of events) that single RunQuery
exceeded Firestore's ~60 s streaming deadline ("Query timed out" /
"exceeded the deadline during execution"), and google-cloud-firestore 2.16–2.18
then crashed inside its own retry path (`'_UnaryStreamMultiCallable' object
has no attribute '_retry'`), so the export failed with a 500.

`iter_pages` issues `limit(page_size)` queries chained with `start_after(last
snapshot)`. Each RPC is small and finishes well inside the deadline, and the
caller still sees one continuous iterator of DocumentSnapshots. Works for
ordered and unordered queries (the client orders an unordered cursor query by
document name).
"""
from typing import Iterator

DEFAULT_PAGE_SIZE = 500


def iter_pages(query, page_size: int = DEFAULT_PAGE_SIZE) -> Iterator:
    """Yield every DocumentSnapshot of `query`, fetched page_size at a time.

    The query must not already carry a limit; any order_by it has is kept
    (the cursor appends the document name as tie-breaker). Do NOT combine
    with a select() projection that omits an order_by field: the cursor is
    built from the last snapshot and needs that field present."""
    if page_size < 1:
        raise ValueError("page_size must be >= 1")
    last = None
    while True:
        page = query.limit(page_size)
        if last is not None:
            page = page.start_after(last)
        docs = list(page.stream())
        for doc in docs:
            yield doc
        if len(docs) < page_size:
            return
        last = docs[-1]
