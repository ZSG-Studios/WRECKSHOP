# WS-155 — Bind worker outputs in paired role publication

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** MAIN and Engine

**Closed UTC** 2026-12-30

**Archive UTC** 2026-12-30

## Finding

The server build exited zero in EN76, then the publication comparison refused an adjacent worker image that Cargo had rebuilt from reviewed inputs. Its expected output map omitted that worker. The next attempt, EN77, stopped before any client command because it checked a second, incorrect ledger path.

## Repair and review

Engine bound the debug and published server and worker pairs to the reviewed build and used the single reviewed ledger for client preflight. Engine Suites independently verified the EN76 output and later preservation of the two pairs. Reproducibility checked the same artifacts against package P45. The comparison continues to refuse unexplained output changes.

## Verification

On 2026-12-30, the ordinary paired server and client publications `50A603D3` and `5F2678BB` each returned native and wrapper exit zero. Engine Suites and Reproducibility matched the scoped source `AF894939`, 271 rows, role inputs `C7524015`, all seven published files, and 37 then 41 protected rows. All eight server-bound rows survived client publication. The worker was byte-identical in the warm run. That proves preservation on the paired route; the changed worker remains evidence from EN76.

## History

- 2026-12-29 · EN76 refused the expected rebuilt worker after the successful build. EN77 refused the incorrect ledger. EN79 passed the corrected preflight and then reached WS-156's separate compilation error.
- 2026-12-30 · Warden closed custody and publication at 17:18 UTC after the two independent readbacks. The four original live outcomes stayed separate.

## Related records

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
