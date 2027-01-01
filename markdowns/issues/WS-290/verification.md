# Verification

[Overview](README.md)

2027-01-01 · Author source readback confirmed matching document roots in the installed producer and verifier. Windows execution is pending.

After independent review and MAIN's release, run `xmake ws --offline test-suite build-website`. Check `homepage`, `rust-guide`, `search-index` and `missing-lock-receipt`. Produce a fresh `website/build` receipt with `xmake ws --offline website`, confirm its staged documents and input map omit `documents/README.md` and include the homepage and guides, and use `xmake ws --offline stale` to verify the fresh subject passes receipt freshness. Preserve previous receipts as historical evidence.
