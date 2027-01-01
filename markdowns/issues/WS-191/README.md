# WS-191 — Prevent alias collisions during evidence readback

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Dependencies and Coordination

**Closed UTC** 2026-12-30

**Archive UTC** 2026-12-30

## Finding

An evidence inspection resolved to a destructive PowerShell alias and removed original trial record files. Earlier timestamps established absence but left the writer Unknown. MAIN's later independent command readback established the alias collision. The missing top-level plan, result and first-selection summaries remain lost.

## Repair and review

The readback workflow now requires full cmdlet names and descriptive helper names. Repository guidance records that rule. Coordination reviewed 82 active templates and 1,018 declarations and found no alias collisions or destructive alias invocations. The separately restored test inventory matched digest `4FF41E39`. That restoration did not reconstruct any trial summary.

## Verification

Independent Release QA matched 86 surviving original files and all 89 source and independent-copy entries for the fresh trial comparison against manifest `FDED6AEE`. Ordinary trial run `BDE49AFA` passed 30/30 with signed zero exits. It is new evidence. The three lost summaries and distinct WS-153 timing and live obligations remain outside its scope.

## History

2026-12-30 — The original record loss and independent command attribution were retained, superseding the Unknown-writer note. Warden closed the workflow incident after Coordination and Release QA completed their independent checks.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
