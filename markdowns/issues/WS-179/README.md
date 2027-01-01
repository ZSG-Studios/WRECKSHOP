# WS-179 — Fix the C and C++ guest linker layout

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Native Guests; Toolchains

**Closed UTC** 2026-12-30

**Archive UTC** 2026-12-30

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

The original Windows nine-guest run failed to link the C and C++ direct modules. Their shared link command needed a data-first layout compatible with the fixed one-page ABI. The separate Luau worker refusal was tracked in WS-180.

## Repair and review

Native Guests updated the shared C/C++ command to select data-first linking without changing the direct ABI or memory limit. Toolchains independently reviewed the command and its registered discovery fixture, with reviewed source `F90D9857` and fixture `70D3CFE4`. The ordinary output used the combined guest compiler adapter `D44BAB2E`.

## Verification

Ordinary nine-guest matrix `44022D17` passed 9/9. The original successful C and C++ children `F68D8F1B` and `336CD594` each passed all 51 registered ABI cases; Toolchains independently confirmed the one-page imports/exports shape and linker inputs. Separate discovery selection 2 in `90E0879D` exercised the same production command. Trigger for recheck: changes to the common linker command or discovery fixture require the affected direct-module and discovery proofs.

## History

- 2026-12-30 — The original C/C++ link failures were retained. The guest pass left discovery outstanding until Warden joined the matching completed selection and recorded closure.
