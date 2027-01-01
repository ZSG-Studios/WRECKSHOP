# Verification

[Overview](README.md)

## 2027-01-01 · Ordinary Windows x64 B26

| Record | Verified identity or result |
| --- | --- |
| Run | `34DA61E7-1866-4912-8104-5985AED012E4` |
| Master | `30C7BA6BBC35C464647D9FA0B1BBE6CBDA5EA4952DF0D21462A2333043FA6190` |
| Plan | `EB5D0180` |
| Selection | `7E186BA4` |
| Terminal | `028114CB`, carrier exit 0, both streams drained, writer released |
| Native helper | `A88AAA7827DEBE0150D904838679A8119E0CD21A0244A010E36D43D2B0DB1C00` |
| Helper dependency record | `85EA9C32C121EFC475DF05B0191656E72448175C7B52C0E02012F48E672503DC` |
| Ordered result | 71 requested, 71 observed, 71 completed, all passing |

The positive control returned an empty finding set. The three row-removal variants required the exact findings for C09 and D426, D456, and the new D490–D493 entries respectively, with finding counts 4, 2 and 8. The comment control returned seven findings including both repaired client presentation and native supervisor anchors. J15 compared the original observations to the checked descriptors. All five changed paths matched the repair manifest in the original source pins. The four new Steady sources were pinned in the same verification.

## Retained failure and remaining checkoff

Predecessor `5133237B` remains failed with zero of 71 completed. Master `33B01D6B`, selection `2406FF50`, exit record `7579D171` and stderr `1F9499AA` are retained. The passing run resolves the ordinary B26 regression on matching inputs. Warden still owns independent issue checkoff and reconciliation of separate consumer receipts affected by the helper changes. Those receipts require their own matching scope. No B26 repeat is called for by this readback.
