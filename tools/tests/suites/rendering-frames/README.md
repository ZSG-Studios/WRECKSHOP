# Rendering evidence

Use the [registered Xmake routes](../README.md) from the repository root after
batch release. Listing needs no compiler, Blender, graphics device or shell
adapter. The six analysis suites use the reviewed host Cargo environment and
the isolated [Rust crate](../../../pipeline/domains/rendering/native/Cargo.toml).
The Foundry suite uses Blender and its bundled Python. The Windows, Linux and
macOS host paths still require platform qualification.

| Suite | Cases | Input and scope |
| --- | ---: | --- |
| `rendering-physics` | 69 | Synthetic fixed work, solve, clock, loss and H11 occurrence checks. The original four-source review remains separate. |
| `rendering-frame-evidence` | 22 | Synthetic camera, request, readback, contact, PF1 and render completion controls. Opaque digest fixtures cannot prove visible pixels. |
| `rendering-display` | 29 | Synthetic settings, original recipients, readiness, schedule and publication order. The authored plan and three scripts come from Gameplay. FullDisplay and AddonDenial still require separate live evidence. |
| `rendering-performance` | 29 | PF1 fixtures. The compatibility performance batch also runs H11. |
| `rendering-frames` | 4 | Original validation directories, launcher receipts, client streams and PNGs. |
| `rendering-timing` | 2 | `ManifestPath` points to an isolated Windows PF1 manifest with one authority and two clients. Both selectors require complete original streams. Server headroom has a separate grade. |
| `rendering-foundry` | 13 | `Blender` points to the local Blender 5.3 executable. See the [installed and source cases](../../../foundry/validation/README.md). |

## Host compiler inputs

For each selected Rust suite on Linux or macOS, include `Linker` and
`LinkerSha256` in that suite's `--test-inputs` object alongside any evidence
keys. Use an absolute path to the reviewed host linker and its 64-digit
hexadecimal SHA-256 digest. macOS also accepts an absolute `SDKROOT`
directory. Windows uses the pinned linker and refuses those inputs.
Foundry takes only `Blender`.

The coordinator passes compiler settings only to Build. The four synthetic
suites receive no external evidence. The timing and frame readers retain
their original evidence keys. The live and public review adapters take the
same host settings directly in `ctx.inputs` and receive their evidence through
separate arguments.

## Captured images

For a full review, replace the example run names in a JSON file such as
`.data/rendering.json`. Include only the suites selected for that invocation.

```json
{
  "rendering-frames": {
    "BlankValidationDirectory": ".data/validation/experiences/movement/multiplayer/<blank-run>",
    "ValidationDirectory": ".data/validation/experiences/movement/multiplayer/<client-run>",
    "Role": "A",
    "ControlValidationDirectory": ".data/validation/experiences/movement/multiplayer/<early-run>"
  }
}
```

```text
xmake ws --offline --test-inputs=.data/rendering.json test-suite rendering-frames
```

- `blank-window` reads the Blank receipt. `movement-window` and
  `contact-after-movement` use A by default, or B, BClean or BCrash. Contact
  needs the earlier ordinary image and the delivered cue. Both image records
  survive a failure of the first one.
- `held-frame-pair` needs the original EarlyMovement A process, held render,
  consecutive unchanged samples, PF1 and matching images. Numbered images
  require the held render completion. Four exhausted candidates fail the
  criterion. Missing or incomplete evidence stays inconclusive. Both outcomes
  block success. Control failure retains `control-partial.json`.
- A focused Blank or held case accepts only its own role when Role is specified.
  Supply one directory for a focused case. Blank and held cases can use
  `ValidationDirectory` when their specific directory is omitted. Use separate
  invocations for focused checks needing different inputs. The corresponding
  original receipts remain mandatory.

For a closed Windows Xmake session use the exact
`.data/validation/launch/<run-directory>` as the selected validation directory.
The reader joins the completed launcher, collection, materialized plan, role
terminal, drained logs, PF1 and retained PNG. A clean Movement client needs
matching baseline, extraction and disconnect epochs. The queued PF1 row for
each Movement or Contact PNG must match the extracted epoch and tick, with
both render and output dimensions matching the image. Full also supplies the
Blank local exit, stdout pin and image. The Blank PF1 digest comes from the
closed trace itself and has no independent collection pin. Crash exits do
not qualify. A held pair requires matching original `frameControlRequested`
flags in the original launcher process and closed collection. Use the flags
retained by those producers. Log markers alone cannot establish opt-in.
Keep the older mirrored validation directories for their original captures.

The analyzer writes each case under `rendering/<case-id>/` within its run.
Retain the original captures, attempts, file digests and failed receipts.
A successful automatic join still needs human inspection of those exact PNGs.
The `live-frames` compatibility report defaults to Blank. Only original
Windows capture scopes qualify for the current Windows-specific control and
timing grades. The offline PNG reader cannot establish GPU operation,
presentation timing or input-to-visible latency. Keep functional frame-control
runs separate from performance measurements.

## Original H11 evidence

The [public evidence reader](../../../pipeline/domains/rendering/evidence.lua)
accepts a reviewed binding file and its independently supplied SHA-256 digest
through `review(ctx, "h11-public", binding, expected)`. The caller retains the
original inputs and the returned file and digest. This is an analysis interface, separate
from the synthetic suite. The binding contains `Sources`, `Control`,
`SolveContexts`, `Witness` and `BoundSources`. Each of Update, Authority, Client
and Extraction has a distinct `SourceRef` and an original file `Path`.
The expected uppercase SHA-256 digests come from `Witness.SourceDigests`.
The witness and independently supplied bindings must agree on the four
references and clock domain. An h11 binding also needs `LauncherResult`, a
`{Path, Sha256}` pair. A client frame inside a hold may retain an
earlier confirmation. Its extraction may follow the resume point. Neither
observation substitutes for the frame stamp.

## Closed display evidence

The reader also accepts two independently pinned inputs. These are offline
analysis functions for native consumers. Gameplay owns the separate
`live-normalize` intake and whole-session checks.

- `full-display` takes exactly `Launcher`, `Receipt`, `Plan`, `Review`, `Journal`,
  `Records`, `Recipients` and `Completions`. Include the original plan octets
  in `Review.PlanBytes`, its independent `PlanSha256`, the unannotated
  `OriginalPlan`, the closed `Application` and, for a split plan, the
  `FullDisplay` value in `ControlExercise`. Use the original Host, A and B
  process records, journal header, ordered rows, footer, and both closed
  client observations. The reader reconstructs the original audience at
  settings acceptance and checks the three decisions before projecting
  visibility, physical contact and the cue.
- `viewer-display` takes the original `Binding`, `Journal`, `Accepted`,
  `Recipients` and `WorkerJoin` records for that projection alone.

The caller must independently establish the original file pins, complete
client capture accounting and validated worker joins. Missing or ambiguous
worker lineage blocks the projection. Neither input establishes movement
restoration, authorization to submit a display request or whole-run acceptance.
