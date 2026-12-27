# The Wasm C ABI and creator bindings

[Platform boundary](core.md#wasm-gameplay-boundary) · [Rust services](bindings.md#module-ownership) · [Gameplay contracts](runtime.md#public-gameplay-contracts) · [Creator exercises](acceptance.md#creator-exercises)

To show that a door is open, a creator reads the hinge angle and compares
it to a threshold. The SDK handles byte offsets,
versions, bit masks, buffers and calls into the host. Every language gets
the same operations and outcomes through one versioned C ABI.

## Reading a hinge angle

The examples below sketch the proposed SDK. The current
[movement ABI v2](runtime.md#keep-the-existing-movement-abi) remains unchanged.
Hinge queries are planned.

Read the signed angle of a hinge in radians from the current tick's view.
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

1. Start with an example a creator can read. Use a specific noun, a familiar
   verb and typed handles. Group operations by task. Keep the common case
   short and move optional controls into named options. Document its cost,
   availability, units and errors where the creator sees the call.
2. [Prove the operation in Bevy](bindings.md#module-ownership). Describe its
   public fields and behavior once under [the ABI](../../sdk/abi/). Group
   definitions by feature. Keep only common value types, status, versioning
   and exchange rules shared across features. A binding never calls a native
   vendor API or reproduces gameplay logic.
3. Generate the C declarations, host records, language bridges, reference
   pages and conformance vectors from that definition. Keep handwritten
   conveniences small and test them against the generated layer. Generate
   editor hints, documentation and examples from the same public names.
   Fail a release check if regenerating changes committed output.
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

## Cost of a call

- Resolve exports once per instance. Prepare a bounded read view for the
  current phase. Read individual values from that view without another host
  round trip per field. Release borrowed views at the end of the phase.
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
| Behavior | Run the same [eleven language fixtures](../../sdk/languages/README.md) with all eight movement masks, coordinate extremes, counter boundaries and a valid request after rejection. For new reads distinguish zero, absent, stale, denied and unavailable. Compare actual results in preview and packaged play. |
| Overhead | Compare the generated binding with a direct exchange of identical records in the same runtime. Separate first load from steady state. Record calls, allocations, copied bytes, live memory, throughput, median, p95 and p99 latency. Include widths 1, 4 and 16 for a future grouped protocol. Do not change v2 for this comparison. |
| Regression | Declare budgets before measuring each target. Flag extra boundary crossings per field, unexpected per-item allocations or copies, changed result ordering and missed budgets. Investigate regressions before shipping a binding. Keep guest runtime startup independent of wrapper costs. |
| Compatibility | Run the last supported guest against the new host. Remove and restore a provider. Exercise the same package and operation in Sandbox and a second experience. Compile the published examples against the shipped bindings, including every supported target and language. |
