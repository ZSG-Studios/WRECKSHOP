# WS-291 — Share gameplay registration assertions across role tests

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Review

**Owner** Networking, with Server independent review

**Next** After J09 reviews the exact seven changed files, verify the six registered launch-trial-rust cases across all three roles under MAIN's matching offline release.

## Finding

The C22 source audit found two registration test bodies copied byte-for-byte across the client, incompatible-client and server roles. Each role-specific file is independently registered and compiled under its original feature configuration. The duplicate bodies are a maintenance concern; no behavioral or runtime failure was observed in this audit.

## Repair and review

C27 moved the two identical assertion bodies into the existing test-only module in [gameplay.rs](../../../game/shared/networking/gameplay.rs). The six physical test leaves now call the corresponding shared assertion. The role-specific includes, filters, app construction, message expectations and case descriptors are unchanged. The installed parent is `68D35E05`; the exact before and after identities are in [Repair](repair.md). J09 independent review is pending.

## Verification

The scoped whitespace check and source readback passed. No code or tests were executed. After review and MAIN release, use each of the six existing `launch-trial-rust` selectors listed in [Verification](verification.md), or reuse a matching released full-suite original on the new hashes. Check each role, filter, source provenance, native result and terminal. Earlier receipts remain historical for the changed sources.

## History

- 2027-01-01 · C22 confirmed two byte-identical groups and retained each registered role source.
- 2027-01-01 · C27 consolidated the test-only bodies on `eb71d739` and released the installed source for independent review.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
