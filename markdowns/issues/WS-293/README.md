# WS-293 — Share trial registration and replay assertions across roles

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Review

**Owner** QA Evidence (J33)

**Next** J14 reviews the seven changed Rust files, then MAIN releases the five offline launch-trial-rust selectors listed in Verification.

## Finding

Three registration tests repeated the same two-leg exercise with only the expected schema differing. Two client replay tests repeated the same ordering and loss checks. Editing one copy could leave another role testing different behavior. No runtime failure was reported.

## Repair and review

Against main eb71d739, J33 moved the assertions into the existing test-only parents in game/shared/trial/application.rs (556e92d3) and gameplay_input.rs (e87dba50). Five role files retain their physical paths, test names and feature gates. The client and server still expect schema 3 and the incompatible client expects 4. The replay check still distinguishes the original, retry and next original. J33 checked the five registrations against the edited sources. J14 independent review is pending.

## Verification

The scoped whitespace check passed. Compilation and execution on the changed inputs are unverified. Require the five exact Windows offline selectors, with separate results for each role. Earlier results cannot prove the changed assertions. No game launch is needed.

## History

- 2027-01-01 · J33 applied the C27 test refactor in the working tree and checked selector identities. No release code or registration changed.
- 2027-01-01 · Recorded the applied changes for independent review before offline verification.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
