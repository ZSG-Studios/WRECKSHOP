# Repair

[Overview](README.md)

**2026-12-29** Only the selected build's shared trial source needed correction. Qualifying the variant maintained the ordinary Copy trait resolution.

## Patch and source record

**Historical applied source.** Shared released `game/shared/trial/timeline.rs` at `E4196517F10E156A0918EE1AA6C26BE28EFA944217BDDE66D708207374A8159F`. The source delta removes the local `Copy` variant import and changes four unqualified uses to `CopyKind::Copy`, leaving trait resolution intact. The preimage hash is Unknown. Engine's successful selected compile on that postimage produced original log `1F7A1B1B` and selected image `3CD50FCC`. This records the compiler repair; the focused command did not require an additional script change.
