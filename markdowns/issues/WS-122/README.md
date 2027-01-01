# WS-122 — Bind the typed original-A contact witness

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Pending live verification

**Owner** Server
**Next** After MAIN releases ContactDenial row 7, bind the typed A witness to its original registration, connection and pre-B slot publication.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

The contact scenario requires a typed original-A witness, but no conversion supplies it from the retained original registration and emitted slot fact.

## Repair and review

The Host slot fact now uses the original admission identity without comparing a per-player generation to the global admission counter. Networking accepted the wave 1 source correction. The installed [contact input reader](../../../tools/pipeline/domains/launch/contact_inputs.lua) at F72FBDEA binds the retained registration to its exact Host slot occurrence by source sequence, process association, player, peer, epoch and tick. It joins Host remote ID to the original client's local ID and checks that client's retained baseline against the slot epoch. This supplies the typed evidence route for the original A witness. It also keeps B's separate assignment and connection evidence. Equal field values from another occurrence cannot replace the retained original.

## Verification

- BATCH-R2 passed `native-rust-server/contact-denial-slots-name-each-admitted-player` (3DF48D11). The independently reviewed First server original (master 339F0C51, case 883994D7) additionally covers both exact admitted slot facts through worker renewal. This is evidence for the slot producer, with genuine live witness conversion still due.
- Next decisive check, after MAIN releases the qualifying row 7 ContactDenial original: use the exact A slot publication before passive B is requested, independently join the corresponding A registration, original A connection and typed witness on the same Host/run/session, then bind B's separate slot and both original baselines before the first offer. Retain the original references, complete Host capture and clean role terminals. [WS-121](../WS-121/README.md) owns the related pre-B delivery proof.
- An independently reviewed qualifying live two-player witness is Unknown.

- First196-E supersedes FP1 First for the changed, individually matched server inputs. The 2027-01-01 Windows x64 run 69403343-2FDC-4430-853F-64F133AD4489 finished at 09:08:31 UTC with 196/196 ordinary passes (master C4E02837, selection 71DC4A91, harness 793893CD). The existing slot case appeared in requested, observed and completed, and its non-diagnostic result FDA4A1086 matched body 3B937363 and declaration 6DD67CD6. Readback matched the selection's authority edges (2AE6C87E), server live module (6800CD9D) and recorder (0498AE78) to the installed source. The selection does not separately list each transitive source file. The leaf covers the typed slot producer through worker renewal. It does not execute the original live A registration-to-connection join in the installed F72FBDEA reader. The genuine row 7 typed witness and both retained baselines remain due.

## History

- 2027-01-01 13:45:03 UTC — Closed Windows receipt readback recorded above; live verification remains pending.
- Wave 1: Networking accepted the source review. The Host slot fact no longer compared its player generation with the global admission counter. The named native slot selector and genuine live witness were required.
- BATCH-R2: the slot case passed (3DF48D11). The live two-player proof remained.
- 2027-01-01: the public writer and independent reader review matched the original Host slot and client connection fields. J37's matching plan retains the same ContactDenial original as the next decisive proof.

### Prior register intake

FIXED, UNPROVED (wave 1, accepted by Networking source review). The Host slot fact no longer compares generation with the admission counter. Proof: `native-rust-server/contact-denial-slots-name-each-admitted-player`; then a genuine two-player witness live. BATCH-R2: the slot case passed (3DF48D11); the live two-player proof remains.
