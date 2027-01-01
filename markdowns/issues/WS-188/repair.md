# Repair

[Overview](README.md)

**2026-12-30.** Tooling & Builds moved workspace helper verification inside the primary publication transaction. Workspace postimage `376112D3` superseded `F5552A2A`. The rejected candidate is set aside, the old helper is restored and no helper receipt is attached on failure. Successful publication carries the verified installed identity.

## Source identities

- `tools/pipeline/domains/build/workspace.lua` reviewed installed `376112D3` supersedes `F5552A2A`. It supplies the verifier to the primary publication transaction and attaches the helper receipt only after success. `tools/pipeline/domains/build/files.lua` owns the backup restore when the verifier refuses.
- `tools/tests/suites/build-cache/suite.json` `A0C03BE7`, `tools/tests/expected.json` `B5D28A1A` and the cache coordinator `4FC0F993` identify the reviewed 12-case registration. The exact commit is Unknown.
