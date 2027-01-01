# WS-188 — Roll back a workspace helper when verification refuses

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Tooling & Builds

**Closed UTC** 2026-12-30

**Archive UTC** 2026-12-30

## Finding

The primary workspace build verified the helper after publishing it and discarding its backup. A verifier refusal could therefore leave rejected bytes installed even though the build failed.

## Repair and review

Workspace postimage `376112D3` superseded `F5552A2A` and moved verification inside the publication transaction. A refusal restores the original and leaves the helper receipt absent. Success attaches the verified installed identity only after the transaction returns. Test Infrastructure registered the workspace-helper-publication fixture and reconciled the suite and inventory to 12. Testing & Validation independently reviewed the correction.

## Verification

Ordinary Windows selection 4 used the real transaction with a controlled verifier. Case `21D51AD9` passed. Rollback receipt `32AE4F7F` restores the original and has no helper receipt. Positive receipt `B218ACBF` matches installed bytes and attaches the receipt. The enclosing native workspace build receipt path received source review only.

## History

2026-12-30 — Registration followed the transaction fix. Warden joined the two original publication arms and closed the scoped transaction issue after MAIN handback.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
