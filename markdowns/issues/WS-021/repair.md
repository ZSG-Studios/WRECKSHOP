# Repair

[Overview](README.md)

## Original finding

The Full evidence reader rejected the native retiredPeer observation kind. A retained NET32 retirement with unknown reason exposed the shape mismatch; that row itself supplied no timeout proof. A valid synthetic timeout row was also rejected, while an independent expiry receipt alone could previously pass.

## Recorded correction

EV38 added the appropriate retirement handling while enforcing actual native admission order, retirement cause and observed idle interval. EV39 and TI46 integrated the reader and fixture registry. The reader postimage was 40568DA61995D710D2F9354E85B0104A746F43B6D708E1A5475B34EC7EB5415C. Full timeout conditions remained separate from the unchanged variant cutoff comparator.

## Dated repair record

2026-12-28: RQ46 retained the original 20/22 outcome and both false accepts; EV38 corrected the failures, followed by independent RQ47 and installed RQ48 verification. A later audit questioned missing individual closure sentences for WS-023/024; the 2026-12-31 ledger reconciliation identified this explicit grouped closure. Actual live timeout and rejoin remained WS-002/022, not credited by these fixtures.

## Public change references

Historical adoption base: 514206316272f87f36adf7be711e82b1d9e206b3. EV39 applied the independently reviewed EV38 patch; Test Infrastructure TI46 owned companion registry integration. EV39 verified exact installed bytes and reverse applicability. Historical patch SHA-256: 2B52F48818851DAFD300BF0BCEFE0CDA629033712A8A9757CE0B1E93139B0111.

| Repository-relative path | Checked before SHA-256 | Installed after SHA-256 |
| --- | --- | --- |
| tools/live/trace.ps1 | 8DFF717623E6893DE3C7693BD28503B6F863CD1F36FEE649FBDA395FD90D284C | 40568DA61995D710D2F9354E85B0104A746F43B6D708E1A5475B34EC7EB5415C |
| tools/tests/multiplayer/trace-cases.ps1 | 6132DB718483DF930DABE38534B57897F0C9D4D0437AB6B44542453734FE2F48 | 1ABAE778DDD67A56E83A84783EAF61F35A38DFAE86914B7E0E65A19B0A5FB3BF |

The installed fixture digest above is EV39's corrected readback; the earlier EV38 prose table omitted one character and is superseded for this identity. The correction admits the native retiredPeer kind without granting timeout credit to an unqualified row, enforces actual admission/retirement order and requires the frozen canonical crash-away expiry observation. It preserves the separate variant comparator. RQ47 independently reviewed the same reader; RQ48 verified installed execution. Exact repository-relative paths and preimages of TI46's companion registry files: Unknown from the records reviewed here; no inferred hunk or current-source qualification.
