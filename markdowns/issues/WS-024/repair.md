# Repair

[Overview](README.md)

## Original finding

The RQ46 proposed-reader review found that a canonical crash-away checkpoint could pass with the wrong observation kind and without the required expiry or native retirement evidence. The same review found reversed native admissions. Exact allocation of these two findings between WS-023 and WS-024 is Unknown in the grouped historical disposition.

## Recorded correction

EV38 required one canonical sample, one phase and one expiry signal with the exact planned selector; omission, duplicate alias or mislabel could no longer bypass the gate. Native admission and retirement ordering was also bound. Full retained its genuine timeout and observed-idle requirements; the separate variant expiry comparator was unchanged.

## Dated repair record

2026-12-28: original false accepts preserved; EV38 replaced the failed candidate, EV39/TI46 integrated it and RQ48 verified adoption. Later missing-closure uncertainty was resolved by the 2026-12-31 ledger reconciliation. Live expiry/rejoin evidence remained separate.

## Public change references

Historical adoption base: 514206316272f87f36adf7be711e82b1d9e206b3. EV39 applied the independently reviewed EV38 patch; Test Infrastructure TI46 owned companion registry integration. EV39 verified exact installed bytes and reverse applicability. Historical patch SHA-256: 2B52F48818851DAFD300BF0BCEFE0CDA629033712A8A9757CE0B1E93139B0111.

| Repository-relative path | Checked before SHA-256 | Installed after SHA-256 |
| --- | --- | --- |
| tools/live/trace.ps1 | 8DFF717623E6893DE3C7693BD28503B6F863CD1F36FEE649FBDA395FD90D284C | 40568DA61995D710D2F9354E85B0104A746F43B6D708E1A5475B34EC7EB5415C |
| tools/tests/multiplayer/trace-cases.ps1 | 6132DB718483DF930DABE38534B57897F0C9D4D0437AB6B44542453734FE2F48 | 1ABAE778DDD67A56E83A84783EAF61F35A38DFAE86914B7E0E65A19B0A5FB3BF |

The installed fixture digest above is EV39's corrected readback; the earlier EV38 prose table omitted one character and is superseded for this identity. The correction admits the native retiredPeer kind without granting timeout credit to an unqualified row, enforces actual admission/retirement order and requires the frozen canonical crash-away expiry observation. It preserves the separate variant comparator. RQ47 independently reviewed the same reader; RQ48 verified installed execution. Exact repository-relative paths and preimages of TI46's companion registry files: Unknown from the records reviewed here; no inferred hunk or current-source qualification.
