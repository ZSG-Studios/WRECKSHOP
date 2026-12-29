# The Wasm C ABI and creator bindings

[Platform boundary](core.md#wasm-gameplay-boundary) · [Creator tasks](creator-api.md) · [Rust services](bindings.md#module-ownership) · [Gameplay contracts](runtime.md#public-gameplay-contracts) · [Creator exercises](acceptance.md#creator-exercises)

To show that a door is open, a creator reads the hinge angle and compares
it to a threshold. The SDK handles byte offsets,
versions, bit masks, buffers and calls into the host. Every language gets
the same operations and outcomes for each supported context through one
versioned C ABI.

The first milestone after Stage 1 **COMPLETE** is
[SDK-FOUNDATION](sdk-tests.md#sdk-foundation). Before adding Stage 2
features, use [the movement exercise](creator-api.md#start-with-movement)
to separate the creator's typed gameplay rule from the existing
[v2 exchange](runtime.md#keep-the-existing-movement-abi). Preserve the
reference packages, wire layout, checks and reply semantics. No new host
operation is needed. SDK tooling owns bridge exports, serialization, build
and packaging. Let creators inspect their inputs and results by field name
without reading the transport record. Keep the ABI reference available
for maintainers. The later hinge example illustrates a proposed API.

## Authoring and gameplay operations

Creators target WRECKSHOP. Every creator-written editor or development
extension runs as a Wasm guest, including C++ compiled to Wasm. The
[authoring operations](creator-api.md#develop-and-inspect-a-project)
share the gameplay ABI's exchange, value types, errors and version rules.
Give each operation a stable ID and declared context. Generate distinct
editor and gameplay modules, completions and reference pages from those
definitions in all nine languages. Keep editor imports out of game builds.

Panel descriptions and events use WRECKSHOP control IDs, typed values and
action names. Bevy entities, Feathers widget types, native window handles
and reflection objects stay inside the Rust editor. Changing the native
widget for a field must preserve its public value, units and event contract.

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
[movement ABI v2](runtime.md#keep-the-existing-movement-abi) keeps its record
layout and behavior. Hinge queries are planned.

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
| C | `wreck_hinge_angle(view, hinge, &angle)` | Check the status before reading the output. |
| C++ | `view.physics().hinge_angle(hinge)` | Inspect the result value or its error. |
| C# | `view.Physics.GetHingeAngle(hinge)` | Inspect a typed result struct with a status and value. |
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

### Changing a field or function

Use one source of truth for a public member. Define each function's
arguments, returns, events and public fields in its owning feature or
publisher contract. Keep private variables and gameplay implementation in
the addon. No other language needs to mirror a creator's local variables.

| Change | Edit once | Verify |
| --- | --- | --- |
| Add an optional field | Declare its type, units, presence rule, default and supported version. | Old callers keep the same result. New callers can distinguish absence from an explicit value where required. |
| Add a function | Assign a stable operation ID, declare its inputs, result, errors, permitted contexts and availability. Implement the behavior once in its provider. | Every binding calls the same operation. Unsupported providers report it unavailable. |
| Correct shared behavior | Fix the owning service or Wasm provider and add a regression case. | Existing callers observe the fix without hand edits to their bindings. |
| Correct one language | Fix its generator module or runtime adapter. | Reproduce the fault in that language and check that the other eight public surfaces stay unchanged. |
| Rename or change meaning | Preserve supported names through a documented deprecation period or publish a breaking version with migration examples. | Detect changes in units, defaults, parameter order and error meanings even if the bytes still match. Never reuse a retired ID. |

Keep one Rust generator with a shared parser, validator and normalized
contract model. Separate language emitters handle spelling, reserved words,
types and error conventions. Resolve common types through explicit imports.
Reject cycles and name collisions after language-specific conversion. Report
the feature, member, source location, affected language and suggested fix.

Use the same generator from Cargo and Xmake. Track dependencies from each
source definition and generator module to its consumers. Rebuild only affected
outputs during development. A shared type change includes all importing
features. A common generator change includes every target. If dependencies
are uncertain, regenerate the whole SDK. Compare each language's public
surface to the last accepted contract and list additions, removals and
compatibility changes before packaging. Publish only a complete, verified
set. A failed run leaves the previous usable set intact.

Use the [change tests](sdk-tests.md#binding-changes) for the first general
exchange and every subsequent public change.

## Symbol names

Every public symbol uses the `wreck_` prefix ([D-15](decisions.md)).

| Kind | Name |
| --- | --- |
| Movement exports | `wreck_buffer`, `wreck_exchange` |
| Script payload export | `wreck_load` |
| Managed exports | `wreck_managed_alloc`, `wreck_managed_load`, `wreck_managed_proof`, `wreck_managed_features`, `wreck_managed_ticks` |
| C constants | `WRECK_*` |
| C# names | `Wreck.*` |
| Managed bundle tag | `WRKD` |

Change a name in the header, host, worker, adapters, all nine examples, build
scripts and tests together, and keep no old alias. The version 2 records keep
their bytes and meaning. The rename passes only if all nine rebuilt fixtures
match the existing byte vectors, a guest exporting only the old names is
refused by name and no old public name remains in WRECKSHOP source. "EGP"
remains the name of the old project.

## First public exchange

**Planned. Shared leads.** Movement v2 carries one fixed record and cannot
carry a hinge read or a motor request. Build the first general exchange
before the stage 2 C++, C# and Luau trials. Engine supplies the worker,
Testing & Validation writes the vectors and Daybreak reviews the validation.
Start after [SDK-FOUNDATION](sdk-tests.md#sdk-foundation), N0-REG and the [symbol change](#symbol-names), with the [live worker exchange](runtime.md#live-worker-exchange)
from stage 1. Call it exchange 1.0. Its version is separate from movement v2.

**Definitions and generator**

- Track one TOML file per feature in `sdk/abi/definitions/`. Use the pinned
  `toml` parser and reject unknown keys. Record operation IDs, versions,
  realms, phases, fields, units, bounds and outcomes. Publisher contracts use
  the same format in their own packages.
- Write one Rust generator in `tools/abi/`. It emits the C header, host
  records, nine bindings, editor hints and reference pages. Keep the output
  order stable. Add the crate to the [expected inventory](audit.md#build-readiness) first.
- Have the consuming Cargo crates call the generator library from `build.rs`
  and write host records to `OUT_DIR`. A clean build on main then runs offline from
  tracked definitions and the usual dependency cache. Expose SDK generation
  as an Xmake task that writes to `.data/build/sdk/`. Commit no generated file.

**Guest exports.** A module implements this exchange or movement v2, named in
its manifest. Never guess from its exports. Require no host import for an
operation. Refuse an undeclared import or export and any Wasm start function.
The host calls the declared initializer explicitly, with its limits already set.

| Export | Purpose |
| --- | --- |
| `wreck_describe` | Return the offset and length of a descriptor with the exchange range, SDK version, buffer capacity and each required or optional operation range. |
| `wreck_region` | Return the offset of the private exchange region. Fetch it again after any guest execution and check the whole span. |
| `wreck_call` | Take the request length. Return the reply length, or zero when the guest rejects the request. |

Keep the payload load and initialization exports of the Luau and Mono
adapters as an internal runtime interface. Creators never call them.

**Envelope.** Start each message with a 40-byte header. Follow it with
records, each a 32-byte header and its payload, aligned to eight bytes. Encode everything little-endian. Zero all padding and
reserved fields, and reject nonzero ones.

| Message header | Type | Record header | Type |
| --- | --- | --- | --- |
| Total bytes | `u32` | Operation ID | `u32` |
| Exchange major, minor | `u16`, `u16` | Operation major, minor | `u16`, `u16` |
| Message kind | `u32` | Request ID | `u64` |
| Record count | `u32` | [Outcome code](#outcome-codes), zero in a request | `u32` |
| Sequence | `u64` | Contract reason, zero if none | `u32` |
| Tick | `u64` | Payload bytes | `u32` |
| Round | `u32` | Transaction group, zero if none | `u32` |
| Reserved | `u32` | | |

The [worker envelope](runtime.md#live-worker-exchange) holds the session, owner
and generation. The host binds these and the current grants, and rechecks
grants at commit. A guest never supplies them.

**One invocation**

1. After load, read the descriptor and negotiate each operation. Send the
   selected versions and grants before any gameplay callback. A failed
   required operation stops activation with zero callbacks.
2. Write the read view and due completions, then call `wreck_call`. The guest
   reads fields from that view and returns queries and commands together.
3. Answer queries that belong to the same phase in another round. Stop at
   the round limit and return `exhausted` for the rest. Never leave a guest
   suspended while the host works.
4. Validate the whole reply first. Malformed framing rejects every record.
   Otherwise return one outcome per independent request, in input order. A
   transaction group commits together or changes nothing.

**Proposed starting limits, unmeasured.** Allow 64 KiB in each direction,
including the worker's own envelope, 256 records and three rounds per invocation. Use the smaller of the host limit
and the guest capacity. Record the measured limits before stage 3.

**Ready for stage 2.** Run the hinge read and motor request from Rust first,
then C++, C# and Luau, through the live worker. Require all of the following.

- Bytes and decoded values match vectors written by hand, including zero,
  absent, `2⁵³ + 1`, an empty batch and a full batch.
- A short header, wrong total, overlapping or unaligned record, unknown
  required operation and nonzero reserved field each fail by name with no
  effect. The next valid exchange succeeds.
- A bad final record in a transaction group changes nothing. An unrelated
  request in the same reply still gets its own outcome.
- Two fresh output roots on main generate identical bytes. Build the host
  offline with dependencies cached and no earlier SDK output.
- All nine movement v2 fixtures keep their record bytes and results.

Add the other five languages for N2. Keep exchange 1.0 experimental until it
meets the [promotion rule](acceptance.md#release-and-compatibility).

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
and lossless decimal conversion. Luau gets the exact value type.
Keep ID construction and comparisons in the SDK. Reject implicit conversion
to or from an imprecise floating-point number.

For future angle queries define a zero pose and a positive joint axis.
Return signed radians. Convert to degrees only for display. Declare wrap
interval, precision, tolerance, tie rounding and overflow for each operation.
Use exact comparisons for IDs, ticks, counters and encoded integer coordinates.
A visual tolerance never decides who owns an object or whether a command ran.

### Outcome codes

**This is the only list of platform outcomes.** Every operation, service and
binding uses these planned codes. Movement v2 keeps its own zero or 48 result.
**Final** means the code settles that request ID.

| Code | Name | Meaning | Final | What the caller may do |
| ---: | --- | --- | --- | --- |
| 0 | `unset` | No outcome was written. Always an error in a reply. | No | Report a binding or host fault. Never treat it as success. |
| 1 | `ok` | A read or query returned its value, including zero or a miss. | Yes | Use the value and its sample tick. |
| 2 | `committed` | The effect was applied once at the reported tick. | Yes | Continue. The same ID returns the same result. |
| 3 | `pending` | Work was accepted, or a resource or first snapshot is not ready. | No | Wait for the completion or read a later view. |
| 4 | `unresolved` | The wait ended or a reply was lost. The effect may have committed. | No | Query the original request ID. Never send the intent under a new one. |
| 5 | `absent` | The target is valid but has no value or sample. | Yes | Read a later view. |
| 6 | `unavailable` | The operation, provider or requested view is missing here. | Yes | Continue without it, or ask again after availability changes. |
| 7 | `busy` | A conflicting change holds the target. Nothing happened. | Yes | Try later with a new ID and a fresh revision. |
| 8 | `denied` | Current rights or policy forbid it. | Yes | Do not retry until rights change. |
| 9 | `stale` | The handle, revision, generation or expired request ID is out of date. | Yes | Resolve fresh state first. Reconcile durable work before a new intent. |
| 10 | `invalid` | A field, range or record is malformed. | Yes | Fix the request. |
| 11 | `exhausted` | A budget, quota or limit was reached. Nothing happened. | Yes | Reduce the work or try after the budget renews, with a new ID. |
| 12 | `timed_out` | The owner ruled out commit at its deadline. | Yes | A new ID is safe. |
| 13 | `cancelled` | The owner confirmed cancellation before commit. | Yes | A new ID is safe. |
| 14 | `incompatible` | Versions or required features do not match. | Yes | Change the package or provider version. |
| 15 | `refused` | A gameplay rule said no, such as insufficient stock. | Yes | Read the contract reason. |
| 16 | `failed` | The owner confirmed failure with no effect. | Yes | Follow the diagnostic. A new ID is safe. |

- Reserve 0–255 for the platform. Never reuse a code. Contracts add detail
  in the separate reason field and cannot redefine a code.
- A caller's expired wait gives `unresolved`. Only the owner can report
  `timed_out`.
- Withhold private detail. If the existence of a target is private, return
  the same `denied` result whether or not it exists.
- In all nine bindings test every code plus an unknown code of 200. Prove
  that `unset`, `absent` and `unresolved` cannot decode as success.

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

Set separate limits for one call, one tick and all outstanding requests. An
interrupted guest call discards everything it proposed and keeps its cost
charged. Independent transactions already accepted stand. A failure after
commit never reverses the effect. Undoing it takes a new authorized request.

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

Review the [creator's first addon](creator-api.md#first-addon) alongside
each binding. Generate language-native names, typed events, units, completion
hints, examples and error guidance from the shared definitions. Use a
language's normal modules, functions and error conventions, including plain
typed functions in C. Keep bridge exports, wire structs, offsets, buffer
allocation for transport and version negotiation inside the SDK. Never
require hand edits to generated files. No shortcut may change authority,
default grants, error semantics or the number of effects.

Each new operation ships with a minimal editable example and a failing
example that explains how to recover. Check the public signature, help and
observable result together under [creator usability](sdk-tests.md#creator-usability).

These checks extend [the WRECKSHOP boundary tests](acceptance.md#wasm-gameplay-boundary).
They are design requirements. The [current worker](../../game/runtime/addon-worker/src/check.rs)
checks individual movement fixtures only.

| Check | Required evidence |
| --- | --- |
| Discoverability | From the shipped SDK and editor, find the hinge read, identify its units, handle a missing hinge and run the example without opening bridge source or writing exchange code. Test a creator unfamiliar with the binding. Record the first point of confusion and revise the example or API. |
| Layout | Compare independent expected bytes with the C header, host and every language. Check size, alignment, offsets, signedness, byte order and limits. Preserve both 48-byte movement records and the 64-byte region. Check the exact [export names](#symbol-names). |
| Behavior | Run the same [nine language fixtures](../../sdk/languages/README.md) with all eight movement masks, coordinate extremes, counter boundaries and a valid request after rejection. For new reads distinguish zero, absent, stale, denied and unavailable. Compare gameplay results in preview and packaged play. Check editor operations in the installed editor and their absence from play. |
| Values and lifetimes | In all nine bindings, compare independent vectors for 2⁵³ − 1, 2⁵³, 2⁵³ + 1, signed and unsigned limits, out-of-range and fractional conversions, nonfinite values, UTF-8, radians, degree display, wrap boundaries, half-unit ties and coordinate round trips. Use an ordinary typed [guest observation](sdk-tests.md#two-independent-verdicts) to verify the decoded status, value, sample revision and exact 64-bit tick. Require a deliberately faulty decoder that maps absent to zero or rounds a tick to fail independently. Verify that views expire on phase exit, growth, re-entry or IPC and that owned copies retain their original values. |
| Commands | Run generated submit, pending, complete and cancel examples in all nine languages. Match each request ID to one terminal result. Distinguish stale, denied, cancelled and committed outcomes. Count one effect on commit and zero on refusal or successful cancellation. Repeated observations cannot repeat an effect. |
| Overhead | Compare a generated call with the same records exchanged directly. Separate wrapper overhead, standalone guest exchange, worker transport and end-to-end time. Split cold and warm samples. Record calls, allocations, copied bytes, live memory, throughput, median, p95 and p99 latency. Compare widths 1, 4 and 16 in the grouped trial below. |
| Regression | Declare budgets before measuring each target. Flag extra boundary crossings per field, unexpected per-item allocations or copies, changed result ordering and missed budgets. Investigate regressions before shipping a binding. Keep guest runtime startup independent of wrapper costs. |
| Live memory | For each language separately, measure every active store count from 1 through 16 with the same pinned runtime, module, payload and workload per owner. Touch private state and record steady private commit across host and workers, plus peaks at each count. Report (commit at 16 − commit at 1) / 15. C# has no memory target ([D-14](decisions.md)). Report its measured use. Report mixed-language runs and two-resident-store parking trials separately. Neither qualifies the active-store measurement. |
| Compatibility | Run the live highest-common-minor fixture and check the added optional field with an unchanged consumer. Separately run genuine prior-release guest binaries across the promised range, including a previous-minor guest with an omitted optional operation, an unsupported major and an unknown status. Remove and restore a provider. Exercise gameplay packages in Sandbox and a second experience. Exercise editor packages across two projects in the authoring host. Compile and run the published examples against each shipped language binding on its supported targets. |

**Grouped movement trial.** This trial for 0B-LAB is a private comparison and
no public operation. Prefix the group with 16 bytes: length, version, count and
zero. Follow it with 1 to 16 movement records in ascending owner order, at most
784 bytes. One duplicate, stale, reordered or invalid entry rejects the whole
group with no change, including when it is the last. Compare every result with
the same records sent one at a time.
