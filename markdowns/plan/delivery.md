# Check order and owners

[Milestones](README.md#delivery-order) · [Acceptance criteria](acceptance.md) · [Source decisions](coverage/acceptance.md) · [Team procedure](../team.md)

Use this order to decide when a result can count. Independent work can start
as soon as its inputs exist. **Stage** is the functional decision point for
the indicated scope. The [acceptance register](acceptance.md) gives the
development window, required observations and failure cases. Repeat mandatory
checks on matched release artifacts before claiming support for a target.

The lead is the responsible discipline. MAIN coordinates acceptance, Testing
& Validation checks the evidence and Daybreak owns the applicable defensive
review. The table assigns no live work. Keep one writer per output, a single
owner for integration and separate results for each target and role.

## First run and parallel work

1. Verify the [checkout and tools](audit.md#build-readiness) and expected
   test list. Keep absent future products visible. A source inventory can
   pass without an editor executable. A product startup check cannot.
2. Prove an empty experience with Sandbox absent. In parallel, test the
   existing movement v2 exchange and prepare the Linux toolchain, editor
   viewport experiment and local package format on independent outputs.
3. Use the [first playable session](runtime.md#first-playable-session) for
   the initial Rust guest and networking results. Capture Windows hardware
   results first, then Linux CPU and headless evidence. Record missing
   platform and scale results explicitly. This does not close N2 or R4.
4. Before the first shared gate, prove the relevant C++, C# and Luau calls
   separately. Use a minimal public-SDK Sandbox and blank mode for the early
   proof. Check a local install, save, reopen, undo and lost connection.
   Begin speech, transfer and scale trials without requiring their full
   release workloads. Finish editor, package and multi-game checks only when
   the needed products exist.

## Qualification order

Each entry names earlier **results** needed to close the check. Where a row
needs a provider, template or installed candidate, build that input first.
Creating a candidate and signing off its conformance are separate steps.
For example, TOOL-01 tests the staged editor and SDK before R5 accepts them.

| Check | Outcome | Lead | Stage | Required results |
| --- | --- | --- | ---: | --- |
| [N0](acceptance.md#native-and-guest-foundation) | Reproducible baseline | Tooling & Builds | 0 | — |
| [N0-REG](acceptance.md#native-and-guest-foundation) | Expected test inventory | Testing & Validation | 0 | N0 |
| [R0](acceptance.md#native-and-guest-foundation) | Legacy consumers and fixture decisions | Testing & Validation | 0 | N0, N0-REG |
| [0A](acceptance.md#native-and-guest-foundation) | Headless world and hierarchy | Engine | 0 | N0, N0-REG |
| [S0](acceptance.md#graphics) | Renderer and producer inventory | Rendering & UI | 2 | N0 |
| [N1](acceptance.md#native-and-guest-foundation) | Startup by product role | Tooling & Builds | 3 | N0, 0A |
| [0B-REF](acceptance.md#native-and-guest-foundation) | Wire and worker conformance | Shared | 3 | N0 |
| [N2](acceptance.md#native-and-guest-foundation) | Live guest operations | Shared | 3 | N1, 0B-REF |
| [0B-LAB](acceptance.md#native-and-guest-foundation) | Matched language workload | Testing & Validation | 3 | 0B-REF, N2 |
| [0B-CS](acceptance.md#native-and-guest-foundation) | Managed guest conformance | Shared | 3 | N2 |
| [R1](acceptance.md#native-and-guest-foundation) | Feature ownership and lifecycle | Engine | 3 | N1, N2 |
| [R2](acceptance.md#native-and-guest-foundation) | Service integrations | Engine | 3 | R1 |
| [R3](acceptance.md#native-and-guest-foundation) | Authoring and cook round trip | Rendering & UI | 3 | 0A, R1, R2 |
| [R4](acceptance.md#native-and-guest-foundation) | Multiplayer correctness | Networking | 3 | N2, R3 |
| [PROFILE-01](acceptance.md#distribution-and-operations) | Local dependencies and removal | Addons & Experiences | 3 | R3 |
| [STORE-01](acceptance.md#gameplay-editor-and-services) | Offline durability and recovery | Server | 3 | R3 |
| [PLAY-01](acceptance.md#gameplay-editor-and-services) | Steam-free installation | Addons & Experiences | 3 | 0A, N2, R2, R3, PROFILE-01 |
| [PLAY-02](acceptance.md#gameplay-editor-and-services) | Shared construction and blank mode | Addons & Experiences | 3 | PLAY-01, R4, STORE-01 |
| [PLAY-03](acceptance.md#gameplay-editor-and-services) | Cross-game reuse and replacement | Addons & Experiences | 3 | PLAY-02 |
| [PROFILE-02](acceptance.md#distribution-and-operations) | Collection, cache and profile history | Addons & Experiences | 3 | PROFILE-01, PLAY-01 |
| [S1](acceptance.md#graphics) | WESL source and diagnostics | Rendering & UI | 3 | S0 |
| [N3](acceptance.md#native-and-guest-foundation) | World and correction regressions | Testing & Validation | 4 | R3, R4 |
| [S2](acceptance.md#graphics) | Graphics behavior | Rendering & UI | 4 | S0, S1 |
| [S3](acceptance.md#graphics) | Editor, baking and UI pipeline | Rendering & UI | 4 | S1, S2 |
| [S4](acceptance.md#graphics) | Shader package combinations | Rendering & UI | 4 | N2, S1, S2, S3 |
| [STORE-02](acceptance.md#gameplay-editor-and-services) | Concurrent transfers and construction saves | Server | 4 | STORE-01, PLAY-02 |
| [OPS-01](acceptance.md#distribution-and-operations) | Play routes, discovery and voice | Client | 4 | PLAY-01, R4 |
| [OPS-02](acceptance.md#distribution-and-operations) | Four listen-host policies | Networking | 4 | R4, STORE-01 |
| [STORE-03](acceptance.md#gameplay-editor-and-services) | Hosted data, analytics and recovery | Server | 4 | STORE-02, OPS-02 |
| [PROFILE-03](acceptance.md#distribution-and-operations) | Update policy and server assignment | Addons & Experiences | 4 | PROFILE-01, R4 |
| [OPS-03](acceptance.md#distribution-and-operations) | Functional Workshop and standalone delivery | Addons & Experiences | 4 | PLAY-01, PROFILE-02 |
| [COMPAT-01](acceptance.md#release-and-compatibility) | Versioned migration fixtures | Shared | 4 | R3 |
| [PLAY-04](acceptance.md#gameplay-editor-and-services) | Composition, conflict and rollback | Addons & Experiences | 4 | PLAY-01, PLAY-02, PLAY-03, STORE-01, COMPAT-01 |
| [PLAY-05](acceptance.md#gameplay-editor-and-services) | Join, update and reconnect | Networking | 4 | PLAY-04, OPS-01, OPS-02, OPS-03, PROFILE-03, STORE-03 |
| [TOOL-01](acceptance.md#gameplay-editor-and-services) | Installed editor and CLI journey | Tooling & Builds | 5 | R3 |
| [TOOL-02](acceptance.md#gameplay-editor-and-services) | Editor-only extensions | Rendering & UI | 5 | TOOL-01 |
| [TOOL-03](acceptance.md#gameplay-editor-and-services) | Git and project recovery | Tooling & Builds | 5 | TOOL-01 |
| [CREATOR-01](acceptance.md#gameplay-editor-and-services) | Published SDK and examples | Shared | 5 | N2, TOOL-01 |
| [CREATOR-02](acceptance.md#gameplay-editor-and-services) | Creator exercises and failures | Testing & Validation | 5 | CREATOR-01 |
| [UI-01](acceptance.md#gameplay-editor-and-services) | Accessible journeys and panels | Client | 5 | R3, S3 |
| [R5](acceptance.md#native-and-guest-foundation) | Shipped SDK and templates | Tooling & Builds | 5 | R3, R4, TOOL-01, TOOL-02, TOOL-03, CREATOR-01, CREATOR-02, UI-01 |
| [N4](acceptance.md#native-and-guest-foundation) | Installed native products | Tooling & Builds | 5 | N2, N3, R5 |
| [N5](acceptance.md#native-and-guest-foundation) | Removed legacy loading paths | Engine | 5 | N4, R5 |
| [R6](acceptance.md#native-and-guest-foundation) | Replacement and retirement evidence | Testing & Validation | 5 | R2, R3, R4, R5, N4, UI-01 |
| [S5](acceptance.md#graphics) | Final shader variants and caches | Rendering & UI | 5 | S0, S1, S2, S3, S4 |
| [S6](acceptance.md#graphics) | Shipped renderer and native output | Rendering & UI | 5 | S5 |
| [PLAY-06](acceptance.md#gameplay-editor-and-services) | Second-machine creator journey | Addons & Experiences | 5 | PLAY-05, CREATOR-01, CREATOR-02, TOOL-01, TOOL-02, TOOL-03, UI-01, N4, R5 |
| [SPEECH-01](acceptance.md#gameplay-editor-and-services) | Offline speech packs and both directions | Client | 5 | N2, PLAY-02, PLAY-03, PLAY-04, PLAY-05, PLAY-06 |
| [PERF-01](acceptance.md#performance-method) | Full yard workload record | Server | 5 | R4 |
| [PERF-02](acceptance.md#performance-method) | Server timing verdict | Server | 5 | PERF-01 |
| [PERF-03](acceptance.md#performance-method) | Normal client frame verdict | Client | 5 | S5, S6, UI-01 |
| [PERF-04](acceptance.md#performance-method) | Crowded client frame verdict | Client | 5 | PERF-01, S6 |
| [PERF-05](acceptance.md#performance-method) | Core scaling and cache experiments | Testing & Validation | 5 | PERF-01, PROFILE-02 |
| [REL-01](acceptance.md#release-and-compatibility) | Final installers and packaged retests | Tooling & Builds | 5 | N4, N5, R5, R6, S6, OPS-03, PLAY-05 |
| [REL-02](acceptance.md#release-and-compatibility) | Side-by-side installs, help and recovery | Tooling & Builds | 5 | TOOL-01, REL-01, UI-01 |
| [LAUNCH-01](acceptance.md#release-and-compatibility) | Full launch decision | MAIN | 5 | All preceding checks |
| [V1-01](acceptance.md#release-and-compatibility) | Stable contract decision | MAIN | 6 | LAUNCH-01, COMPAT-01 |

## Handoffs that span stages

- **Feature and guest parity.** Test [module removal and the public ABI](acceptance.md#wasm-gameplay-boundary)
  from the first provider through installed builds. Require the same shared
  behavior with the correct dependencies for each role. Repeat R1 on the
  imported and packaged results. Require each provider before its creator
  exercise. Record all eleven exercises separately from the eleven languages.
- **Local and hosted state.** Stage 3 proves local construction. Repeat its
  durable checkpoints under the declared supported load in STORE-02 before
  STORE-03. An early estimate of concurrency cannot qualify that load.
  Keep compatibility samples from the first versioned formats. Use existing
  versions during development and require real prior-minor upgrades when
  they exist. Rerun COMPAT-01 for the release and stable support windows.
- **Distribution.** Produce a collection fixture after local installation
  so PROFILE-02 can run independently of final Workshop support. Complete
  functional OPS-03 before PLAY-05. After S3–S5, repeat the packaged
  Workshop path and the join, update and recovery cases for REL-01. An
  earlier functional result alone cannot qualify the installed product.
- **Performance.** From the first live network build, record the three
  [performance verdicts](acceptance.md#performance-method) at each milestone.
  The PERF rows above describe the final evidence review. When the full yard
  is unavailable, report that fact on dependent stretch results and still
  measure the supported load, ordinary play and applicable scaling cases.
  Never record a pass without the matched workload.
- **Launch and later products.** LAUNCH-01 includes the
  [release decisions](acceptance.md#release-decisions), including fair play,
  core independence and negative controls. A missing mandatory result
  blocks the affected release. Repeat the applicable checks on Apple
  silicon and the [mobile client matrix](acceptance.md#mobile-client-parity)
  for their own releases. Keep V1-01 a separate compatibility decision.

## Evidence and recovery

When the order changes, compare the table with the acceptance register.
Require one row per check, a named lead from the team roster and a stage
within the check's development window. Each prerequisite must appear earlier
in the table and close by that stage. Expand the launch row to include every
preceding check. Trace back from V1-01 and reject cycles or unreachable rows.
Check for implicit dependencies in the instructions as well.

For each result record the check, target, role, exact inputs, expected
behavior, command, observed result and recovery point under the
[evidence rules](acceptance.md#evidence-rules). Compare expected, selected,
executed and passing cases. Preserve failures and exclusions. On a changed
dependency or failed case, identify affected consumers and invalidate their
stale results. Correct the earliest failing prerequisite and repeat the
affected cases using the same inputs. Continue independent work only within
its authorized scope. A plan entry never grants approval to publish.
