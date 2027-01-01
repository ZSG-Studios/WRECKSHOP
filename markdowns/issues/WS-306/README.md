# WS-306 — Use an eligible FullDisplay run label

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Engine
**Closed UTC** 2027-01-01
**Archive UTC** 2027-01-01

## Finding

The first Full3 diagnostic, `56002093-7052-4834-8D51-838869D96D2C`, failed during approved session preparation before any game role started. Its proposed run leaf ended in `-l62-f3`. The general stage and identity paths accepted that leaf, but the selected FullDisplay provider requires a timestamp followed by `-s1-full` and a numeric leg. The Full5 proposal shared the incompatible suffix pattern and was withdrawn before capture or launch.

## Repair and review

The replacement proposal uses a fresh `-s1-full3` root for the diagnostic and a distinct fresh `-s1-full5` root for the credited candidate. Stage, identity, capture, live setup and readers stay bound to each case and its own originals. The existing Lua, native helper and Rust fixture guards remain in force. Review the exact corrected packet after the signed repair handback. See [repair](repair.md) and [review](review.md).

## Verification

The old stage label failed before any game role in original 56002093. The corrected s1-full3 label passed preparation and reached provider-ready and native Host, Blank, A and B startup in B8A99907. QA Infrastructure verified restoration of all eight process-local settings. Signed verification 2CFD3EF1 establishes the naming correction. The later role-barrier failure, unresolved Full-data release, withheld readers and separate Full5 and stage acceptance retain their own dispositions. See [Verification](verification.md).

## History

- 2027-01-01 UTC · Warden closed the scoped label correction under L128 after verifying signed revision 831F29F2.

- 2027-01-01 UTC · Warden assigned the operating-packet naming defect to Engine after confirming the preparation-only refusal and no game-role start.

- 2027-01-01 UTC · The first repair-record START (39FF13EE…) refused the initial unsupported State value. No baseline or repair append was accepted. Intake now uses the valid Repairing state.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
