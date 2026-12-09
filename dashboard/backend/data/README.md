# data/

`disposable_email_blocklist.conf` — from
https://github.com/disposable-email-domains/disposable-email-domains (CC0 1.0,
public domain). Snapshot 2026-12-09, 10,829 domains, one per line. Used by
`applicant_review.py` for the `email_disposable` flag. Refresh by replacing the
file; a different path can be given with `APPLICANT_REVIEW_DISPOSABLE_FILE`.
Historical check on 2026-12-09: 0 of 1,034 screener e-mails matched.
