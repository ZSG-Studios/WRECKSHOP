# Repair

[Overview](README.md)

2026-12-31 — Rendering added original launcher-result checks to native readers, then extended them to timing and live comparison. Timing bound the snapshot reader to the completed run. Live comparison added origin verification using the recorded run.

## Applied source

Applied rendering reader changes under `tools/pipeline/domains/rendering/native/src/` include these reviewed source identities. Hashes are SHA-256 prefixes.

| Source relative to the native source directory | Before | After |
| --- | --- | --- |
| `main.rs` | `9B5644DD` | `418E5623`, then `B9C06595` |
| `frames.rs` | `07E53FEE` | `944961B9` |
| `performance.rs` | `05F4A10B` | `A61AF781` |
| `timing.rs` | `2BAC51D9` | `DF2493A1` |
| `run_result.rs` | New | `D3E93CAC`, then `7923D549` |
| `timing/snapshot.rs` | `B801CF93` | `5D66B81B` |

The comparison and evidence readers were applied in `tools/pipeline/domains/gameplay/live.lua` (`0A490210` → `096509F5`), `tools/pipeline/domains/gameplay/compare/checks.lua` (`0F223D71` → `9F096212`), new `tools/pipeline/domains/gameplay/compare/origin.lua` (`611779F2`), and `tools/pipeline/domains/rendering/evidence.lua` (`0D704F38` → `C3B7F57D`). The changes bind evidence to the original successful launcher result.

Case registration updated `tools/tests/suites/rendering-performance/suite.json` (`5867EFDC` → `F7FF5434` → `A9001834`) and `tools/tests/suites/gameplay-compare/suite.json` (`12E83E29` → `159C77E9` at this step). The five rendering case descriptors are under `tools/tests/suites/rendering-performance/cases/`. The comparison case uses `tools/tests/suites/gameplay-compare/cases/unrecorded-subject.json` and its Lua companion. These are the reviewed staging identities. Other changes later affected some of the same files.
