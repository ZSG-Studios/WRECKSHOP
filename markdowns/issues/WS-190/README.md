# WS-190 — Refuse a mismatched explicit nested project

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Engine Suites and Workflow Tooling

**Closed UTC** 2026-12-30

**Archive UTC** 2026-12-30

## Finding

An explicitly requested nested project lost its build file. Xmake discovery returned a stock catalog, and the wrapper did not refuse the mismatch. The failed batch completed no cases and left two unstarted. The actual fallback root was Unknown in the original evidence.

## Repair and review

Workflow Tooling integrated entry postimage `D709B3A9` to verify the original explicit project and file selections against the resolved root and file before public dispatch or fixture lease intake. The guard rejects empty, repeated and mismatched explicit operands. Implicit discovery remains supported. Engine Suites owned the nested-checkout fixture and its route diagnosis, with Test Infrastructure responsible for inventory.

## Verification

The corrected ordinary Windows batch `CD89D327` passed all three selections, master `DEDE0FF7`. The nested control bound the actual inner root and commit, verified the no-Git refusal, and required the exact missing-project refusal without a stock catalog. The initial conflict refusal started no child. Original failed master `6F1C9D8D` remains retained.

## History

2026-12-30 — Engine Suites traced the failed dispatch to project auto-selection. Workflow Tooling integrated explicit binding, and Warden independently joined the successful three-selection successor and closed the issue.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
