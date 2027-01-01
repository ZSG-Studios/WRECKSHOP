# Verification

[Overview](README.md)

## 2027-01-01 · Pending focused Windows proof

Only static source readback is recorded for these postimages. After J14 reviews the five installed files and MAIN releases the exact Windows inputs, run these registered `launch-trial-rust` cases:

- `client-receipt-preserves-original-retry-and-unknown-results`
- `incompatible-client-receipt-preserves-original-retry-and-unknown-results`
- `client-receipt-distinguishes-passive-from-missing-ledger`
- `incompatible-client-receipt-distinguishes-passive-from-missing-ledger`

Require one passing result for each exact selector under its original role. Both roles must preserve appended, unknown retry and not-appended outcomes, and distinguish an observed passive ledger from an unavailable authored ledger. Record the role harness and terminal receipts against the reviewed files.
