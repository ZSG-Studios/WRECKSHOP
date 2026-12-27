# The Wasm C ABI and creator bindings

[Platform boundary](core.md#wasm-gameplay-boundary) · [Creator tasks](creator-api.md) · [Rust services](bindings.md#module-ownership) · [Gameplay contracts](runtime.md#public-gameplay-contracts) · [Creator exercises](acceptance.md#creator-exercises)

To show that a door is open, a creator reads the hinge angle and compares
it to a threshold. The SDK handles byte offsets,
versions, bit masks, buffers and calls into the host. Every language gets
the same operations and outcomes for each supported context through one
versioned C ABI.

## Authoring and gameplay operations

Creators target WRECKSHOP. Every creator-written editor or development
extension runs as a Wasm guest, including C++ compiled to Wasm. The
[authoring operations](creator-api.md#develop-and-inspect-a-project)
share the gameplay ABI's exchange, value types, errors and version rules.
Give each operation a stable ID and declared context. Generate distinct
editor and gameplay modules, completions and reference pages from those
definitions in all eleven languages. Keep editor imports out of game builds.

Most non-basic WRECKSHOP tools ship as separately toggleable Wasm extensions
using the same public authoring operations as community tools. Bundling a
tool leaves it optional. Keep its settings and dependencies scoped to that
tool. Reserve native editor code for concrete core responsibilities and
the Rust services that implement the public operations.

Only the authoring host offers editor operations. Opening a document
does not activate a tool. Close registrations, pending work and document
handles when the tool stops or the project closes. Keep document edits and
undo history through disable and re-enable. Play starts new gameplay instances
with the selected project's client and server profiles. Editor calls are
absent there, including in preview. A game may emit [diagnostic events](diagnostics.md#what-wasm-authors-can-add)
without acquiring an editor interface. Verify the split with
[real tool packages](sdk-tests.md#wasm-authoring-tools).

## Reading a hinge angle

The examples below sketch the proposed SDK. The current
[movement ABI v2](runtime.md#keep-the-existing-movement-abi) remains unchanged.
Hinge queries are planned.

At tick N, read the signed angle in radians from the previous committed
post-physics sample (N−1). Return the sample tick with the angle. A new
hinge with no sample returns `absent`. A crossing during step N first
appears in the N+1 view with sample tick N. Test that boundary in every
binding, including two fixed steps in one rendered frame.
In Rust a successful read returns a value. The caller can propagate an error
with the usual `?` operator.

```rust
let angle = view.physics.hinge_angle(hinge)?;
if angle.radians() >= open_at.radians() {
    show_open_indicator();
}
```

The same read should feel natural in each language. These names are design
examples. The operation and its meaning are shared.

| Guest | Proposed read | How the caller handles failure |
| --- | --- | --- |
| Rust | `view.physics.hinge_angle(hinge)?` | Match a typed error or propagate it. |
| C | `ws_hinge_angle(view, hinge, &angle)` | Check the status before reading the output. |
| C++ | `view.physics().hinge_angle(hinge)` | Inspect the result value or its error. |
| C# | `view.Physics.GetHingeAngle(hinge)` | Inspect a typed result struct with a status and value. |
| TypeScript | `view.physics.hingeAngle(hinge)` | Narrow the result by its tag to read the value or error. |
| JavaScript | `view.physics.hingeAngle(hinge)` | Check the same result tag. Provide completion hints in the editor. |
| Luau | `local angle, err = view.physics:hingeAngle(hinge)` | Handle the named error when the angle is absent. |
| Zig | `try view.physics.hingeAngle(hinge)` | Propagate the error or handle it with `catch`. |
| Odin | `angle, err := physics.hinge_angle(view, hinge)` | Check the returned error before using the angle. |
| C3 | `physics::hinge_angle(view, hinge)` | Handle the optional result and its fault. |
| AssemblyScript | `view.physics.hingeAngle(hinge)` | Inspect a typed status and angle using reusable result storage. |

The value zero is a real angle. A stale hinge, missing feature or denied
read must produce a distinct outcome. The binding documents the reference
pose, positive direction, range, sample tick and units. Changing the motor
is a separate command with its own result. A submitted change is pending
until the host confirms it.

## One definition per feature

These steps describe platform primitives. For [creator-defined APIs](contracts.md),
keep the schema with the publisher's reference package. Generate consumer
and provider bindings against the existing exchange. The provider runs in
its own Wasm store. Adding a member requires no native registration or
shared memory. Follow [service dispatch rules](service-boundary.md#admission-and-authority).

1. Start with an example a creator can read. Use a specific noun, a familiar
   verb and typed handles. Group operations by task. Keep the common case
   short and move optional controls into named options. Document its cost,
   availability, units and errors where the creator sees the call.
2. [Prove the operation in its owning host](bindings.md#module-ownership). Describe its
   public fields and behavior once under [the ABI](../../sdk/abi/). Group
   definitions by feature. Keep only common value types, status, versioning
   and exchange rules shared across features. A binding never calls a native
   vendor API or reproduces gameplay logic.
3. Track the definitions, generator pins and independently authored test
   vectors. Generate C declarations, host records, language bridges, editor
   hints, reference pages and examples under `.data/` in each of two fresh
   roots. Compare the generated bytes and verify behavior against the
   independent vectors. Keep handwritten conveniences small and test them
   against the generated layer. Retain the exact immutable, versioned SDK
   and documentation artifacts separately as release evidence.
4. Keep a compact C surface with fixed-width fields, explicit layout,
   little-endian encoding, typed opaque handles and length-delimited data.
   Specify size, alignment, ownership, lifetime and valid ranges. Keep guest
   offsets within the guest exchange. Native addresses, C++ object layouts,
   Rust enums, Bevy entities and language exceptions never cross it.
5. Assign a stable operation ID and version. Resolve feature availability at
   load. Add compatible fields only with explicit defaults and size rules.
   Give breaking changes a new version, keep retired IDs reserved and run
   older supported guests unchanged. Publish migration examples and the
   supported range. An unavailable operation cannot silently succeed.

## Compatibility and values

Negotiate each operation at load. Select the highest common minor within
the requested major. A missing provider, incompatible major, disjoint minor
ranges or unknown mandatory field makes that operation unusable. For a
required operation, stop activation and identify the package and version
ranges. For an optional one, report `unavailable` and keep independent
calls working. Use a stable exchange so an optional feature never becomes
a mandatory Wasm import. Run the same guest with its optional hinge v1
provider absent, v2 only and v1 restored. Only the last run returns angles.
Keep the current movement v2 exchange fixed. Never reinterpret its reserved
words as a version handshake.

For the live negotiation fixture, build a consumer supporting 1.0–1.2
and keep its binary unchanged. With a provider supporting 1.1–1.3, require
discovery and an invoked operation to use 1.2. In this fixture, add an
optional sample revision in 1.2. Use an independently authored reply vector
with tick 2⁵³ + 1 and revision 2⁵³ + 3. Compare the guest's decoded fields
with that vector. With a 1.1-only provider, the same binary must still read
the sample and report the revision as absent. Keep this controlled check
separate from genuine prior-release binaries under COMPAT-01 and V1-01.

Map unknown status codes to a typed unknown result carrying the original
number. Never infer success, retry a write or read an undefined output
from an unfamiliar status. Agree on the meaning of newly optional fields
before using them. Preserve unknown optional data through a round trip.

Keep signed and unsigned 64-bit fields exact. Use the language's exact integer
type when available. Otherwise generate a value type with two 32-bit halves
and lossless decimal conversion. Give JavaScript and TypeScript a BigInt
interface where the pinned guest supports it. Luau gets the exact value type.
Keep ID construction and comparisons in the SDK. Reject implicit conversion
to or from an imprecise floating-point number.

For future angle queries define a zero pose and a positive joint axis.
Return signed radians. Convert to degrees only for display. Declare wrap
interval, precision, tolerance, tie rounding and overflow for each operation.
Use exact comparisons for IDs, ticks, counters and encoded integer coordinates.
A visual tolerance never decides who owns an object or whether a command ran.

## Commands and completion

Ship a second short example in each language. A guest requests a change to a
hinge motor and receives a pending receipt. It displays the committed state
only after a matching completion. A cancellation before commit can finish the
request without an effect. If commit wins the race, return the existing
completion. Record one authoritative terminal result per request. Repeat the example
with a delayed reply, duplicate receipt and removed hinge. The example
should require no manual callback registry or busy loop.

Separate a caller's wait deadline from the operation's outcome. Only the
owner can report a terminal timeout after ruling out commit. If a durable
reply is lost, retain the request ID and reconcile the [original receipt](packages.md#saves-and-services).
Do not issue a new write on an unknown outcome. Test a committed transfer
with a lost reply, worker replacement and repeated cancellation. Require
one debit, one credit and the same committed result on reconciliation.

## Cost of a call

- Resolve exports once per instance. Prepare a bounded read view for the
  current phase. Read individual values from that view without another host
  round trip per field. A view expires at the end of its phase or earlier
  if the backing storage changes. Never retain a borrowed address across
  guest execution, memory growth, re-entry or process communication. Reacquire
  a fresh view after the transition. Copy only needed values for deferred work.
- Keep scalar reads straightforward. Reuse exchange storage. For many items,
  submit a bounded batch and preserve input order and individual statuses.
  A group of independent queries and a transaction that commits together
  have different semantics. Do not make an ordinary caller manage a batch.
- Keep slow work such as database commits, speech and terrain generation
  off the tick thread. Return a typed request ID and report completion or
  cancellation through the same feature. Avoid polling once per entity.
- Keep formatted diagnostics and text conversion off the normal numeric
  path. Measure copies across the guest, worker and host separately. Do not
  claim zero-copy or allocation-free behavior without measurements.

## Binding acceptance

These checks extend [the WRECKSHOP boundary tests](acceptance.md#wasm-gameplay-boundary).
They are design requirements. The [current worker](../../game/runtime/addon-worker/src/check.rs)
checks individual movement fixtures only.

| Check | Required evidence |
| --- | --- |
| Discoverability | From the shipped SDK and editor, find the hinge read, identify its units, handle a missing hinge and run the example without opening bridge source or writing exchange code. Test a creator unfamiliar with the binding. Record the first point of confusion and revise the example or API. |
| Layout | Compare independent expected bytes with the C header, host and every language. Check size, alignment, offsets, signedness, byte order and limits. Preserve both 48-byte movement records, the 64-byte region and the existing exports. |
| Behavior | Run the same [eleven language fixtures](../../sdk/languages/README.md) with all eight movement masks, coordinate extremes, counter boundaries and a valid request after rejection. For new reads distinguish zero, absent, stale, denied and unavailable. Compare gameplay results in preview and packaged play. Check editor operations in the installed editor and their absence from play. |
| Values and lifetimes | In all eleven bindings, compare independent vectors for 2⁵³ − 1, 2⁵³, 2⁵³ + 1, signed and unsigned limits, out-of-range and fractional conversions, nonfinite values, UTF-8, radians, degree display, wrap boundaries, half-unit ties and coordinate round trips. Use an ordinary typed [guest observation](sdk-tests.md#two-independent-verdicts) to verify the decoded status, value, sample revision and exact 64-bit tick. Require a deliberately faulty decoder that maps absent to zero or rounds a tick to fail independently. Verify that views expire on phase exit, growth, re-entry or IPC and that owned copies retain their original values. |
| Commands | Run generated submit, pending, complete and cancel examples in all eleven languages. Match each request ID to one terminal result. Distinguish stale, denied, cancelled and committed outcomes. Count one effect on commit and zero on refusal or successful cancellation. Repeated observations cannot repeat an effect. |
| Overhead | Compare a generated call with the same records exchanged directly. Separate wrapper overhead, standalone guest exchange, worker transport and end-to-end time. Split cold and warm samples. Record calls, allocations, copied bytes, live memory, throughput, median, p95 and p99 latency. Compare widths 1, 4 and 16 for a future grouped protocol. Keep v2 unchanged. |
| Regression | Declare budgets before measuring each target. Flag extra boundary crossings per field, unexpected per-item allocations or copies, changed result ordering and missed budgets. Investigate regressions before shipping a binding. Keep guest runtime startup independent of wrapper costs. |
| Live memory | For each language separately, measure every active store count from 1 through 16 with the same pinned runtime, module, payload and workload per owner. Touch private state and record steady private commit across host and workers, plus peaks at each count. Report (commit at 16 − commit at 1) / 15. Compare C# with the 0B-CS 2 MiB trial. Report mixed-language runs and two-resident-store parking trials separately. Neither qualifies the active-store measurement. |
| Compatibility | Run the live highest-common-minor fixture and check the added optional field with an unchanged consumer. Separately run genuine prior-release guest binaries across the promised range, including a previous-minor guest with an omitted optional operation, an unsupported major and an unknown status. Remove and restore a provider. Exercise gameplay packages in Sandbox and a second experience. Exercise editor packages across two projects in the authoring host. Compile and run the published examples against each shipped language binding on its supported targets. |
