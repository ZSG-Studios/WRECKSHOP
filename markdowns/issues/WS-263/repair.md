# Repair

[Overview](README.md)

2026-12-31 — Testing & Validation registered the `native_source` companion for `gameplay-compare/unrecorded-subject` and added the missing fixture to the source inventory check.

## Applied source

The reviewed registration draft for `tools/tests/suites/gameplay-compare/suite.json` records `159C77E9` → `883D0A30`. The applied change adds the following field to the existing `unrecorded-subject` entry.

```diff
-      "file": "cases/unrecorded-subject.json"
+      "file": "cases/unrecorded-subject.json",
+      "native_source": "tools/tests/suites/gameplay-compare/cases/unrecorded-subject.lua"
```

The source-inventory correction was applied in `tools/tests/suites/layout/cases/registered-sources.lua`. The explicit companion makes the registered source discoverable to layout validation. Revision `dca92ed003215a5b0d636b6ec38d0a2bb7827043` preserves the two files at Git blobs `8a11d528ae8ac444b43a8c679811ec9a50ad6863` and `c01589e0bbbf95e198c26ee3ccc7fe50d0f65c53`, respectively. The exact integrated registration pair and the reviewed before/after SHA-256 identities for the historical layout fixture correction are Unknown.
