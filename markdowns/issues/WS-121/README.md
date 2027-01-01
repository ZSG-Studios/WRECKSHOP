# WS-121 — Publish the original A slot before passive B starts

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Pending live verification

**Owner** Server
**Next** After MAIN releases ContactDenial row 7, prove original A slot consumption before passive B is requested, with zero handoff loss.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

The original A slot observation is buffered until other traffic or shutdown, so the launcher can miss the genuine assignment before starting passive B.

## Repair and review

The original Host check compared a per-player generation with a global admission count. These identify different events, so B could lose its slot fact and a renewed worker could lose A's. The installed [slot producer](../../../game/server/authority/contact_denial_slots.rs) at 31BBA6DB uses the original admission identity. The ordinary asynchronous authority writer flushes each slot observation after serializing it. Networking accepted the wave 1 source correction. The independent publication readback confirmed the linked mapping from the original Host identity to the emitted peer, remote ID, player, epoch, slot and tick. The after-close fixture can verify written values, but closing the stream can mask an omitted immediate flush.

## Verification

- BATCH-R2 passed the registered selector `native-rust-server/contact-denial-slots-name-each-admitted-player` (3DF48D11). Testing independently joined the later Windows x64 First server original (master 339F0C51, case 883994D7) to the matching slot producer at 31BBA6DB. The case covers both admitted players and the worker renewal, with slot mappings 7→1 and 8→2. It does not exercise pre-B delivery or live flushing. Reuse this scoped proof while the matching source and harness contract remain applicable.
- Next decisive check, after MAIN releases the qualifying original ContactDenial run (row 7): observe A's authentic slot on the same Host and admission, bind the original A client connection and retained prefix, and show that the launcher consumed A's exact slot row before requesting passive B. Retain B's independently assigned slot, the admitted A/B baselines, the complete Host journal and clean original terminals. The bounded asynchronous handoff must show zero loss.
- An independently reviewed qualifying live pass is Unknown. The related typed A consumer is [WS-122](../WS-122/README.md).

- First196-E supersedes FP1 First for the changed, individually matched server inputs. The 2027-01-01 Windows x64 run 69403343-2FDC-4430-853F-64F133AD4489 finished at 09:08:31 UTC with 196/196 ordinary passes (master C4E02837, selection 71DC4A91, harness 793893CD). The existing slot case appeared in requested, observed and completed, and its non-diagnostic result FDA4A1086 matched body 3B937363 and declaration 6DD67CD6. Readback matched the selection's authority edges (2AE6C87E), server live module (6800CD9D) and recorder (0498AE78) to the installed source. The selection does not separately list each transitive source file. This proves the selected native slot operation on the newer evidence. Pre-B delivery, original launcher consumption and zero loss in the live asynchronous handoff still require the original row 7.

## History

- 2027-01-01 13:45:03 UTC — Closed Windows receipt readback recorded above; live verification remains pending.
- Wave 1: Networking accepted the source review. RQ87 independently verified isolated publication on SV70 in 104.116 seconds. Actual integration, original writer and launcher transfer were pending at that point.
- BATCH-R2: the slot case passed (3DF48D11). The live two-player proof remained open.
- 2027-01-01: independent Windows selector readback confirmed reusable offline authority coverage, and the public writer/reader review kept immediate live delivery as a separate obligation. J37's current matching plan retains the same row 7 original.

### Prior register intake

FIXED, UNPROVED (wave 1, accepted by Networking source review). Proof: `native-rust-server/contact-denial-slots-name-each-admitted-player`. Live proof still required. Earlier: RQ87 independently verified isolated publication on SV70 in 104.116 seconds. Actual integration, original writer and launcher transfer remain pending. Audit: `server/authority/contact_denial_slots.rs:47` compares a per-player generation with the global admission count, so B gets no slot fact and a renewed worker loses A's. Also blocks WS-122. BATCH-R2: the slot case passed (3DF48D11); the live two-player proof remains. Handoff: The live run must show no loss in the writer's bounded asynchronous handoff, and that the launcher read A's slot row before requesting B.
