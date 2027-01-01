# WS-018 — Disjoint native component selectors

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Tooling & Builds

**Closed UTC** 2026-12-28

**Archive UTC** 2026-12-28

## Finding

The component selector and fixture could accept a copied occurrence from the wrong group. TI40 retained the historical TB32 false positive.

## Repair and review

TB35 separates timing, lifecycle, restoration-job, restoration-stop and restoration-adapter identities; selectors enforce owning namespace, global ordinal disjointness, count and ordered digest. The copied WH9 occurrence is a rejection control only, with distinct positive groups. Missing rows and wrong harness reject; the corrected wrong-harness fixture actually changes binary identity. RQ44 and SV35 independently matched merged inventory, layout and selected results.

## Verification

Warden closed 2026-12-28 22:38:08 UTC. Five groups passed 25/25 named cases on server-only Windows binary 27757C024515EC6ACE2CD7021CF832BF4A96C4A6CE68AC7A3687D2731B313FCA: timing 8, lifecycle 4, restoration-job 6, restoration-stop 1 and adapter 6. Inert selector log A8BC10596EE68DF011D3A0771657BD1173896D6A2312A540CA11A17AB47AF1A6; adapter receipt C96F4F0AE92DCB83EFB81F06FAA72478CCB5875191F10E527215AC173ADC33F4; lifecycle receipt 95A7B8434F9813539B640D06A68B74D41B2D39A6DBC35B09158A81738823DCFE. DB53 recorded outer launcher and Cargo zero; no separate successful inner lifecycle receipt was exported, so scope relies on exact named public terminal assertions. Preserve original false positive and later corrected evidence; no genuine Host restoration or both-player Full credit follows.

This is historical closure on the stated inputs, not proof for current changed inputs. No additional check is owed for this closed scope. Only a newly established affected change or regression would require a newly assigned check; unchanged historical checks need not be repeated.

## History

2027-01-01: Created this retained public detail from the hash-joined Warden disposition and scoped original reviews. No individual intake row was available in the historical register inventory. Missing facts remain Unknown. No new execution or reassessment was performed.

Original closure disposition (historical):

2026-12-28 22:38:08 UTC · Closed WS-017 and WS-018 for exact Windows server component and selector defects. MAIN, Server and Release QA matched 25/25 named native checks across five disjoint groups on one server-only image. Late final-poll outcome and cross-selector refusals passed their respective controls. RQ44 and SV35 retain failures and test scope. Genuine host restoration and both-player Full remain open under WS-001/007.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
