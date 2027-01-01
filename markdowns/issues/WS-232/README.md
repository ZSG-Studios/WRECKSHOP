# WS-232 — Require fixture controls to reach their intended checks

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Networking and Client

**Closed UTC** 2026-12-31

**Archive UTC** 2026-12-31

## Finding

Some controls could pass through their own calculations, accept an unrelated error, miss dependencies loaded by the launcher, or leave a package-input case untested on Windows.

## Repair and review

Crash-cutoff controls call the original collection check and require the expected refusal. The import inventory follows relative modules and includes the launch loaders. Role checks now require the intended diagnostic message. The Windows package-input case covers the same refusal contract, and the paired-trial input case checks changed inputs through the source reader. Shared reviewed the crash and import work. A later expansion of the import scan changed its bytes, so the earlier review did not cover that expansion by itself.

## Verification

Warden accepted the crash-exit controls (`4D04708B`), import inventory (`6E3D4DFA`), precise role-stop refusal (`9E8B943E`), paired-trial source change (`62B39D5C`), and package-input refusal (`A36805DB`). The paired-trial case establishes source checking only. It supplies no pair-comparison or batch-runner verdict. The record does not establish a general Windows link-handling result.

## History

- 2026-12-31 — Source review initially left the paired-trial and package-input coverage unproved. Warden later closed the issue using the five scoped results.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
