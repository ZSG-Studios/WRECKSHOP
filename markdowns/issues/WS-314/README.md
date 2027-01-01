# WS-314 — Recheck the Clean-stop cutoff after visual readiness

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Pending live verification
**Owner** Daybreak Lead
**Next** MAIN must release the reviewed current runtime batch that proves genuine visual readiness, guarded quit publication and retirement under the unchanged original cutoff; retain the offline source proof and keep WS-255 timing and WS-313 cleanup obligations distinct.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

The launcher can check Clean-stop BeforeTick before waiting up to five seconds for mandatory visual readiness, then publish quit without a fresh cutoff check. Previously eligible cached Host time does not prove publication remains inside the original exclusive window. Full3 original `B8A99907-AB90-4B54-873F-73BE17FDBC06` contains later stop/retirement observations, but their causal timing remains unproved.

## Repair and review

Lead integrated the independently reviewed v2 into launcher `02429ED14C3C554410F301F6B67C9CF532DBF802753CFA0002AD29EFDBBB65B2`. After mandatory visual success, bounded Clean stop refreshes the existing budget, supervisor and Host observations, then places the strict cutoff immediately beside quit publication. It retains visual proof and all controls, with no widened allowance. Crash and Clean without BeforeTick preserve their prior paths. The later Protocol diagnostic launcher `AC11C6A04823BBC280ABE210C9456A60D41E6BE5CAF3373685855F9ECBBE2C10` retains the complete tested stop function byte-for-byte. Signed repair and independent review phases are complete. See [Repair](repair.md) and [Review](review.md).

## Verification

Released Windows x64 offline run `9F04EAD6-E845-4CA4-8E84-6CB51A32B270` passed all three selections, including 39 actual production stop-body controls on the exact tested source vector. Master result SHA-256 `84FB19A99A00739008511DE80D7FBB03D4BDC87BE1402494D27B59DB6B9880A2` and cutoff case `694865AB06E3996723416DAA5DD6E82D25A30A60BF6933610270858768267217` are retained. The carrier returned zero with drained streams and no new windows. The signed verification phase completed against these original results. This establishes the offline refusal/publication boundary; actual visual provenance, quit latency, multiplayer completion and retirement remain unproved. Fresh observations do not make the comparison and native write atomic. The original runtime cause and WS-255 retirement proof remain separate. See [Verification](verification.md).

## History

- 2027-01-01 UTC · MAIN L123 accepted Warden WS-314 intake under Lead; L130/L131 selected current v2 after the WS-307/308 handbacks. Original failures and older proposals remain preserved.
- 2027-01-01 UTC · L155 focused batch passed three selections; L172 repair FINISH returned folder revision `BF88CBDA601D54F39ADF7D87DE742BEAEE05E81D3A47133FBBE8802F2E39BF1F`. Engine completed independent review, then QA Release L175 verification FINISH returned `E61D3C91C56CE7FB7807DEE02CA208FFE7E80DB519F554198AF27C2FB5D53311` with original terminal SHA-256 `49716E63FDFE9735148D238DA211376DB717E25D0C4E5C92B81B8507AEC4ED82`. MAIN L177 assigned this overview update. The issue stays open for mandatory runtime proof.
