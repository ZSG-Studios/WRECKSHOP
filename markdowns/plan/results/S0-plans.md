# Stage 0 plans for Linux, local packages, and the editor viewport

**Result ID `S0-plans`. Stage 0 planning deliverable reviewed.** This record
covers the three plans required by the [delivery order](../delivery.md).
It provides no implementation or release verdict.

## Review record

| Plan snapshot | Author | Independent reviewer | Reviewed source and outcome |
| --- | --- | --- | --- |
| Linux CPU and headless | Headless server planning | Build and tooling review | Reviewed against `6acf32dc` and accepted with two command corrections, both present in the verified snapshot. |
| Local packages, revision 6 | Package delivery planning | Package safety review | The plan cites `740a3238`. The initial review against `2999933b` raised gaps. The revision 6 review approved the plan by inspection after the release-gate and setup cases were corrected. |
| Editor viewport, revised | Viewport design | Client experience review | Approved as Stage 0 planning. The text includes the review’s start/end frame intervals, physical pixel-size observation, matched baseline, observer-mode exclusion, and click forwarding. The GPUI CE source read was `7321f20018618a6258abf3b194d080981ca1e3d5`. It remains a proposed pin for implementation. |

The SHA-256 values below were verified against the three plan snapshots.

| Snapshot | SHA-256 |
| --- | --- |
| Linux | `FA2606CA61E6B8C0D9D4DB0D8DEAFB9B62ACEE912D29BC55DA36DC1E7FE9E7C8` |
| Local packages | `D8ACB417A19A43B97AE772880D4ACD012D5C5C663A2893A9D1D27A5993636009` |
| Editor viewport | `B2B02627C0366C23B74BDDF1DBA412BB9BD43A711CE9205914C234605C06DF56` |

Earlier decision and delivery cross-check: `03207c04f097c606fee4c61750b207a70c85412f`.
The Windows inputs declare Rust `1.101.0` and
`x86_64-pc-windows-gnullvm` under D-10. D-18 selects GPUI CE without a
fallback. D-21 calls for a single implementation. D-22 sets the nine guest
languages. These are declared inputs and decisions.

**Planned operations executed in this record:** 0. The Linux plan records
three earlier successful dependency-graph queries at `6acf32dc` using a
populated cache. Those results cover dependency resolution only.

## Current validation scope

The assembled record was reviewed by inspection against the delivery and
setup rules at `75ac6fe24845aa219565317ec1e8922078b32012`. Release QA
independently reviewed the assembled record, and the project lead accepted
the Stage 0 planning deliverable.

Run WRECKSHOP validation from local `main`. Use fresh ignored data and
output roots under `.data/` for clean setup and disposable data-only fixtures
for controls. Record the revision and fixture inputs. Keep clean setup, warm
offline reruns, and cache-only bootstrap distinct.

Use the WRECKSHOP entry point for each planned check and independently
observe its result. Linux coverage uses the platform launcher, headless
lifecycle and guest worker path. Local package coverage uses the offline
library and profile lifecycle. Viewport coverage uses the standalone editor
and an outside observation of the displayed Bevy frame. Routine vendor
suites are outside this product validation scope. The [dependency validation
rules](../delivery.md#dependency-validation) and [build readiness
rules](../audit.md#build-readiness) govern these checks.

## Linux CPU and headless

After N0 and N0-REG, complete the Windows-first Stage 1 handoffs and
LIVE-01. For Linux, use Fedora on WSL 2 for CPU and headless validation.
Qualify the proposed Zig and Rust linker setup before bootstrap, then check
pinned tools, cache-only setup, builds, role separation, worker and guest
results, and the headless lifecycle. Compare protocol identities before the
Windows-client session against a Linux host. Cover 0A, CORE-00, and the Rust
scalar 0B-REF subset when the Linux commands exist. Planned positives
include nine guest fixture passes, no graphical dependencies in the server
role, and clean headless shutdown. Controls include a named missing archive,
`Checksum mismatch` for a changed cached archive, `unknown builtin` for a
retired language selector, a mismatched protocol refusal, and detection of
one missing committed tick.

Linux execution, the Windows-to-Linux session route, native packaging,
graphics, and the two pairs using a graphical Linux client remain open.
WSL timing does not qualify PERF-02 or native hardware. The minimum Linux
release and glibc floor are unset. The validation environment and the
Windows-to-WSL network route still need qualification.

## Local packages

Carry the Stage 1 movement contract and module identity into Stage 2.
Qualify DuckDB on the Windows LLVM target by committing, closing, reopening
and reading a row before library work uses it. Freeze the versioned
manifest and content-digest choice before building reproducible releases.
The proposed first library contains the blank experience, movement
experience, and its Rust addon. Installation leaves the active selection
intact. Selection, update, recovery, and removal use the activated lock of
the default profile. Expected controls include `not a package library`
for an invalid destination, `movement needs movement-rust 0.1.0` for an
incomplete set, and `no successful start to return to` when recovery lacks
a successful activation.

The first offline install is a Stage 2 trial. PLAY-01, STORE-01, PROFILE-01,
and final package qualification remain separate. Third-party execution
stays gated on ISO-01. Digest choice and limits, DuckDB link and recovery,
old package-format treatment, and the launch first-run experience remain
unsettled or unproven. The platform-specific file-link refusal still
requires a test environment that can create the fixture.

## Editor viewport

GPUI CE owns the standalone desktop shell. Bevy handles viewport rendering
and gameplay input, and Bevy UI owns the running game interface. Editor Play
uses the standard loader and public Wasm gameplay path in a separate check
after EDIT-01.

After N0 and N0-REG, freeze inputs and limits, pin GPUI CE and the observation
tools, and qualify the Windows LLVM link. Prove headless Vulkan and Direct3D
11 texture sharing and synchronization before the first window or authoring
features. Then compare displayed Bevy frames with the matched baseline and
exercise sizing, input, accessibility, device recovery, and teardown.
Planned controls include a flipped image, a hidden second window, one
150 ms stall, and a retired frame shown after resize. The plan requires one
authoring window and no fallback. EDIT-01 stays open until every required
row can run and passes within its frozen limits.

The sharing path, capture tools, device-loss recovery, multi-display
exercise, and Linux and macOS viewport paths remain unqualified.
The planned mode, device-loss and multi-display checks need pinned
observation tools and a display setup that supports those cases.
