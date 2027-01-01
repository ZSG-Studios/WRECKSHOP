# Review

[Overview](README.md)

2027-01-01 · Studio · Editor traced the loader, native snapshot and staging loop, receipt membership and hash validation, and exact root comparison. Author readback confirmed the same root order in the two installed sources. J30 independent review of that pair is pending. No independent acceptance or execution result is recorded.

## 2027-01-01 · J30 independent source review

Engine Suites approves the scoped source change. The installed producer SHA-256 `73ED53AA33483446F8D14141EF10ACE6A23D284D10B7B557C092F2A7528ABC21` and verifier SHA-256 `71872F4225B76F5AB9F0FE3C015B65929D0C76E733466673D315C27310FB085F` match the earlier independent readback. Against `eb71d7399093866ad031a41db1519c8a158bf0cc`, each file changes only the same ordered source-list entry, from `documents` to `documents/index.md` followed by `documents/guides`.

The [Astro loader](../../../website/src/content.config.ts) reads the homepage and guide Markdown. The [producer](../../../tools/pipeline/domains/build/lifecycle-native/src/website.rs) keeps the guide subtree, verifies staged bytes, and rechecks the source snapshot after the build. The [receipt verifier](../../../tools/pipeline/domains/build/consumers_native/src/outputs.rs) expects the same ordered roots and still checks tool identities, distribution membership and hashes, and the homepage, Rust guide, and search asset. Starlight, Astro, and npm inputs are unchanged. Receipts with the previous root list become stale under the new verifier and remain historical evidence.

After MAIN releases the Windows proof, run all four `build-website` cases. Produce a fresh offline `website` receipt, confirm the staged homepage and guides are present and `documents/README.md` is absent from staging and the receipt input map, then require `stale` to report `website/build` as `current`. Source review complete. Windows execution and issue closure remain pending.
