# WS-128 — Read the role-graph probe's actual exit status

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Dependencies and Tooling & Builds

**Closed UTC** 2026-12-29

**Archive UTC** 2026-12-29

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

DEP20 exited 1 before role-graph dispatch. The compared paths normalized to the same checkout, but a caller-local LASTEXITCODE shadowed the Lua probe's actual process status. Neither Cargo nor the world checks started. Original terminal evidence 870F0CF3 was retained.

## Repair and review

DEP21 used a fresh scope and the actual process result. MAIN identified the scope error, and RQ89 independently bound the replacement results to the corrected run. An audit of the other exact initializers found no matching use of the faulty pattern.

## Verification

An inert control first verified propagation of the actual status. The role graph then exited 0 and the world checks exited 0, with 35/35 world and 24/24 Rust cases. G1 and N3 had separate records. DEP21 terminal evidence 9FA279A1 closes the scoped status propagation defect.

## History

- 2026-12-29 08:58:59.588 UTC — DEP20 failed before role dispatch.
- 2026-12-29 09:00:30.466 UTC — Status control passed.
- 2026-12-29 09:01:27.990 UTC — Role graph exited 0, 148.402 seconds after the original failure. World checks exited 0 at 09:01:58.539 UTC.
- 2026-12-29 09:10:19 UTC — Recorded closed.
