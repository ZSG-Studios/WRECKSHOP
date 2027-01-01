# WS-186 — Preserve native guest worker failure receipts

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Tooling & Builds and Native Guests

**Closed UTC** 2027-01-01

**Archive UTC** 2027-01-01

## Finding

The native guest worker path could replace the original Cargo exit with a generic failure. A separate guest error reader used a primitive unavailable in its Lua sandbox.

## Repair and review

The worker producer records the actual exit before raising and leaves a failed worker receipt. The selected guest is blocked before execution or publication. The reader uses the supported protected-call import and reads exit and log evidence independently. Native Guests integrated the correction, Tooling & Builds and SDK reviewed it, and Reproducibility checked the original evidence.

## Verification

The accepted isolated Windows control retained worker receipt `B4B28016` with Cargo exit 101 and same-run blocked guest receipt `0F7FE020`. There was no guest publication. Build-cache controls cover missing and unreadable streams. Shared accepted the result and MAIN authorized closure. The earlier offline dependency refusal before worker startup proved exit propagation only. WS-181 retains the successful worker and wrapper proof.

## History

2026-12-30 — Source corrections and replay controls were reviewed, with the real worker-negative proof still outstanding.

2027-01-01 · UTC date correction. The earlier public history attributed the final proof and closure to 2026-12-31. Original worker receipt `B4B28016` and verifier `C5785773` establish 2027-01-01 UTC. MAIN authorized closure at 02:10:46 UTC that day. The closure and archive dates now use that verified day; the original December 31 attribution is retained here as superseded history.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
