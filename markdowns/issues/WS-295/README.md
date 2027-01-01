# WS-295 — Share gameplay wire framing assertions across roles

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Integrated pending offline verification

**Owner** Creators · Wasm Host

**Next** After independent review and MAIN’s exact Windows release, run the three registered launch-trial-rust role checks for wrong-magic-reserved-status-and-zero-identity-refuse.

## Finding

The client, server and incompatible-client wire-framing cases had byte-identical test bodies. Keeping three copies made it possible for a framing or status assertion to diverge across roles. The three physical test leaves are needed for role-specific registration and execution.

## Repair and review

Moved the repeated assertions into `check_selection_records` in the existing test-only wire module. Each role leaf calls the same helper with the original fixture and keeps its physical path, feature gate, function name and selector. Release code and registration were outside the edit. Independent review by J12 is pending.

## Verification

The owner compared the three original leaves, read back the installed edit and checked diff whitespace. No test ran on the installed revision. The next Windows batch must pass the client, server and incompatible-client selectors separately and bind each result to its registered physical leaf and shared declaration.

## History

- 2027-01-01 · Consolidated the repeated wire-framing assertions against eb71d739. Short integer and native-reader assertions stayed inline. Released the four-file test edit for independent review.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
