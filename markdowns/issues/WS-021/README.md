# WS-021 — Full reader rejected retired-peer observations

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Evidence; Release QA and Test Infrastructure

**Closed UTC** 2026-12-28

**Archive UTC** 2026-12-28

## Finding

The Full evidence reader rejected the native retiredPeer observation kind. A retained NET32 retirement with unknown reason exposed the shape mismatch; that row itself supplied no timeout proof. A valid synthetic timeout row was also rejected, while an independent expiry receipt alone could previously pass.

## Repair and review

EV38 added the appropriate retirement handling while enforcing actual native admission order, retirement cause and observed idle interval. EV39 and TI46 integrated the reader and fixture registry. The reader postimage was 40568DA61995D710D2F9354E85B0104A746F43B6D708E1A5475B34EC7EB5415C. Full timeout conditions remained separate from the unchanged variant cutoff comparator.

## Verification

RQ47 independently passed 22/22 exact controls on that reader. RQ48 verified the byte-identical installed reader and helper, standalone reader success and an eight-suite aggregate with 122 ordered PASS rows. Terminal digest: 0D36BAC2CE3149C2C9985426EEAA462FF402A27F293BB2D4D2D7A1346725176F. Warden closed WS-021/023/024 together at installed reader scope on 2026-12-28 at 23:06:14 UTC.

This is a historical closure on the stated inputs and scope, not a current-source pass. Later changed inputs require matching qualification of affected checks. Remaining blocker within this recorded closure: none recorded. Next decisive check: Unknown until an affected input or requirement changes and MAIN releases its reviewed batch.

## History

2026-12-28: RQ46 retained the original 20/22 outcome and both false accepts; EV38 corrected the failures, followed by independent RQ47 and installed RQ48 verification. A later audit questioned missing individual closure sentences for WS-023/024; the 2026-12-31 ledger reconciliation identified this explicit grouped closure. Actual live timeout and rejoin remained WS-002/022, not credited by these fixtures.


[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
