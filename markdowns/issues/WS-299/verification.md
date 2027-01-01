# Verification

[Overview](README.md)

2027-01-01 · The new controls are pending. QA Infrastructure owns the focused scheduler fixture, and MAIN controls its execution release.

2027-01-01 — Windows x64 offline test-batch A913138C-1F81-4AD2-89EC-D5C8C967138E passed 10/10. Receipt SHA-256 3F7776E30F76B363FAFD9AC023F5BB2FA3725EA7B712D5DCA8DD31D4BB349BE5. MAIN matched every requested, observed and completed selection to its original case receipt and all 64 source pins.

Local main eb71d739 with input manifest 5C6979BE97DD232EFD6E8EAF9CE0D2A0890164C150BB3F1431A824113E5E0DA8. Lua parse passed 156/156. The launcher exited 0 with streams drained. The workflow-scheduling batch covered turn-stale-roster, roster-replaced, turn-recovery, dispatch-recovery, dispatch-pickup, dispatch-missed, dispatch-denied, dispatch-restart, dispatch-permissions and dispatch-thread. The tests covered pending and restored slots, the 16/17 boundary, bad table rows, duplicate identities, protected completion and recovery. Denial, pause, active-turn suppression and loss of all active turns were synthetic controls. A targeted result could not verify the next full interval.

One live chat was created in Rotating. MAIN verified pickup, KEEP before archive, removal and restoration under the same ID and original title. At 15:15:52 UTC the restored reviewer was idle. One wake produced an active turn and pickup at 15:15:58. The independent verdict was dated 15:16:23. The gap stayed on record. MAIN left the active turn uninterrupted and verified two completed turns total. Final KEEP archive and removal at 15:17:58 returned occupancy to zero. No ongoing monitoring or autonomous restart was demonstrated.

## 2027-01-01 · Independent B16 checkoff evidence

QA Release checked the ordinary Windows x64 offline workflow-scheduling suite A42B1CB3-E9E7-4503-8F03-7889BD5FD045. It exited 0 with both streams drained. The plan, master, standalone selection and all 109 original case receipts agreed. All 109 requested, observed and completed entries passed, including the ten WS-299 controls named above. All 163 recorded source pins matched the installed files. The master SHA-256 is BB5A16F148F45EC7754629BAE0811C5852AD816003C4B7F35E0BB081CCD5CB82 and the selection SHA-256 is BC09F5F4182DA88F5290F563A9979B389F97A02C19C23A548A9A1A86DF96CD8F. The earlier 10/10 result is retained for its original inputs. The full suite covers the later delivery and dispatch-thread revisions.

The original R16-01 and R16-02 independent reviews came from distinct turns by the same specialist. Their SHA-256 digests are 81F60F05F52E7D827EFBF30E117481B89F7A7A5433FDD2E424DC72A10D067384 and F548F7CDAA7EC21D561F637E2A4630A9D8163C86B73163977DC80D6B6D3828AE. The first review found the malformed separator handling and incomplete pool assertions. The second approved the corrected code and controls. The five implementation and fixture pins still match. The full suite records the later scheduling guide revision B3F367D5.

The desktop exercise retained the first KEEP archive and an exact same-ID and same-title restore. The restored reviewer was idle at 15:15:52 UTC. One wake returned pickup at 15:15:58, the source verdict was dated 15:16:23, and that turn completed at 15:16:30. Final KEEP archive at 15:17:58 left zero occupied slots. This establishes one bounded recovery from an observed gap.
