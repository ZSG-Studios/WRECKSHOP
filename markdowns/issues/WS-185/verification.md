# Verification

[Overview](README.md)

## 2027-01-01

The current ordinary native client recovery passed all 39 cases, including the restored-overlap control (leaf `70F107EEB28E1D7BA2B87DB74947A44EEA703C98B53DA151DF469241F67C35FC`). The standalone movement fixture passed with 61 controls (leaf `6642A45CDBD8252A5EFDA35A1C110EBDCBB9BAE9F007F1B22D8214FFAAA31A53`). The historical `trace-verdicts` parent `9EDC5229` passed with 56 trace and 16 movement cases. Its source closure differed from the reviewed successor. It remains historical evidence.

## 2027-01-01 — Current aggregate

B05 original `9374DC8A-4F3F-4AF1-8633-871AF7C6AB3E` finished with signed exit 0 and drained streams. Master `EA7D45826A4FB3C7FD9E1772317FB28322AD5744A2473033E22E59424C6A2537` and selection `7561529E5966752FD4BFEE95D57737FC8908A0E1113919FB07CE0B089985C642` agree on 16/16 ordered requested, observed and completed cases. Parent `19F83EE0F7DD264FB95A9D39B6CC63A995775B03D6590C1621CE08BA6930F8DE` passed with seven positive and 49 refusal labels in observation `4712C5047752A7D6F3A5825BA8C3691DB768E9CEBA63F468FAAABC13AC70BCD4`.

| Evidence in the same original | Bound result |
| --- | --- |
| Trace source vector and verdict | `A920CC0B` matched 229/229; `B58E6816` passed all 56 registered trace cases. |
| Movement source vector and verdict | `7BF66192` matched 190/190; `0D931DF0` passed all 16 registered movement cases. |
| Executed-bytes child | `AFEB412F` passed and identifies the same original. `3F81A780` records the 61-control passing movement observation. |
| Outer vector | All 799 source rows match the currently reviewed inputs. |

Engine independently read the operator terminal, exact nested order, same-run case results, observation and current source rows. Changes to any of the bound rows require review of the affected evidence only. The live join remains due. Follow the original +166/+167/+168 Host edge, +184 A checkpoint, then the original B admission and +784 baseline after the credited EarlyMovement release.
