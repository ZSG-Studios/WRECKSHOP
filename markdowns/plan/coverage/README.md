# EGP plan review

[WRECKSHOP plan](../README.md) · [Source audit](../audit.md#source-record) · [Library decisions](../libraries.md) · [Acceptance](../acceptance.md) · [Fixture index](fixtures.md)

This is the detailed crosswalk from all six archived EGP planning documents to WRECKSHOP. Start with the [current decisions](../README.md#confirmed-scope). Use a row below to find an inherited detail, its WRECKSHOP interpretation and the section responsible for it. The main engineering plan, the individual decisions and the linked acceptance cases work together. A historical proposal cannot override a current product decision.

## Creator tool decision

The current Wasm-only creator boundary supersedes the archive's native C++
editor-extension mechanism. All creator-written developer tools, including
editor extensions, run as Wasm. C++ compiles to Wasm through the common
language bindings. A distinct authoring SDK uses the common versioned Wasm
exchange with explicit local enablement, project scope and bounded grants.
The built-in Rust GPUI/Bevy host alone remains native. Keep authoring
operations absent from player builds and ordinary gameplay.

Source headings such as T421 preserve archival terminology. Adapted rows
retain commands, panels, inspectors, undo, installation, disable, recovery
and tool-free export while retiring creator native loading and full editor
privilege. Wasm admission and effective containment still require evidence;
local approval and signatures establish neither. See the [creator workflows](../editor.md#creator-workflows).

## Reviewed inputs

The archive is `old/EnhancedGodotProject/Plan/` at EGP commit `250464515e856dde6c06e39b7cde4b2c8e73c6fd`, Git tree `b6c7ebca49e44a560bbd641b50b348bc25755503`. The review covers every physical line of the six files in that tree. Earlier Gantril, Framework and lab material is covered to the extent recorded in these documents. The archive is a read-only reference and is unnecessary for building, testing or using WRECKSHOP.

| Key | Source review | Lines | Decisions | Headings | Table headings | Dividers | Fences | Blank |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| M | [Master Plan](master.md) | 995 | 524 | 65 | 30 | 30 | 2 | 344 |
| T | [Technical Specification](technical.md) | 522 | 275 | 33 | 18 | 18 | 4 | 174 |
| S | [Shader Packs](shaders.md) | 302 | 183 | 15 | 8 | 8 | 0 | 88 |
| A | [Acceptance Matrix](acceptance.md) | 111 | 72 | 8 | 6 | 6 | 0 | 19 |
| E | [Embedded Source Audit](embedded.md) | 556 | 338 | 28 | 26 | 26 | 2 | 136 |
| R | [Roadmap Coverage](roadmap.md) | 384 | 297 | 16 | 13 | 13 | 0 | 45 |
| | **Total** | **2,870** | **1,689** | **165** | **101** | **101** | **8** | **806** |

Each content line has a separate decision, including table entries, samples, examples, qualifications and notes. A single line can specify several related checks. Each source heading carries its original number and key. Each file lists the exact remaining formatting lines under **Source formatting**. Table headings describe their associated entries. Delimiters, fences and blank lines complete the accounting. The 1,689 decisions count content lines. Several lines may describe the same feature, and none establishes a test result.

## Finding a requirement

The key identifies the file. For example, **M298** means line 298 of the archived master plan. Find `| 298 |` in [Master](master.md) and follow the linked [construction section](../runtime.md#from-movement-to-construction). The corresponding [PLAY-03 case](../acceptance.md#gameplay-editor-and-services) checks reuse of an unchanged sensor and race mode. The WRECKSHOP-specific [empty experience check](../acceptance.md#core-game-independence) proves the core works without Sandbox.

| Disposition | How to use it |
| --- | --- |
| Keep | Preserve the behavior, constraint or test. Apply the current product scope and platform order. |
| Adapt | Preserve the purpose with the stated change of owner, engine, interface, workload or timing. |
| Retire | Leave the identified legacy route behind for the stated reason. Retained behavior still needs a working successor. |
| Trial | Compare the stated candidate or workload before making a promise. A selected technology can still need a trial for versions or deployment. |
| Defer | Keep the work visible outside the indicated milestone until the stated need arises. |
| History | Retain provenance, an earlier observation or a comparison input. It grants no WRECKSHOP approval or test result. |

### Beyond the line count

- The [individual fixture register](fixtures.md) expands the embedded audit into 48 scene and resource cases, 35 supporting files and 45 validation IDs. Each has a planned check or a retirement reason.
- The [library register](../libraries.md#profile-register-for-the-46-historical-modules) accounts for each of the 46 legacy module names. The selected integrations are [Glaze](../core.md#platform-data), [FastNoise2 with FastSIMD](../core.md#terrain-and-procedural-textures), [sherpa-onnx](../packages.md#offline-speech), [DuckDB across all database roles](../packages.md#one-database-engine) and [Landmass with Rerecast](../runtime.md#character-navigation). Each still needs implementation and measured evidence.
- The [57 acceptance checks](../acceptance.md) retain their IDs. Each of the [eleven creator exercises](../acceptance.md#creator-exercises) is independent of the eleven-language SDK list. Require the same observable behavior wherever each exercise applies.
- The [shader inventory](shaders.md) preserves the purposes of file groups and generated stages. It does not commit the project to a Godot renderer conversion. Verify real Bevy pipelines, WESL admission, CPU checks and GPU output separately.
- The [roadmap](roadmap.md) records deferred work, historical questions, API findings, sample lineage and failure cases. Older schedules, staff instructions and test outcomes remain historical.

## Checking a revision

1. If the optional archive is present, compare `git -C old/EnhancedGodotProject rev-parse HEAD:Plan` with the tree above. Compare the six names and blob IDs from `git -C old/EnhancedGodotProject ls-tree HEAD:Plan` with the individual source headers. Check the actual input bytes as well as the Git tree before reusing a review.
2. Count the physical lines of each source. For each number, require exactly one corresponding content row, numbered heading or explicitly listed formatting line of the same type. Compare actual rows to source meaning, including negative, optional and conditional outcomes. Numeric coverage alone cannot establish semantic fidelity.
3. Resolve each destination and heading. Compare ID sets and the grouped input lists against the separate acceptance and fixture registers. On a change to the source or to an approved WRECKSHOP choice, update the affected rows and their owning sections together. Preserve the reason for any intentional difference.
4. Keep planning and runtime evidence separate. Follow the [evidence rules](../acceptance.md#evidence-rules) when the implementation exists. A complete source map cannot establish playability, performance, target compatibility, packaging, store acceptance or release readiness.
