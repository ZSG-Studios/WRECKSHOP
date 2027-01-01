# Verification

[Overview](README.md)

## 2027-01-01 · Original timing evidence readback

Watchdog authorization was recorded at 15:24:22Z. The first actual pass at 15:24:59.3390518Z was 37.3390518 seconds later, exceeding 30 seconds by 7.3390518 seconds. The next four recorded intervals were 38.2963382, 41.1357209, 38.3952094 and 34.3611272 seconds, with excesses of 8.2963382, 11.1357209, 8.3952094 and 4.3611272 seconds. These remain observed coverage gaps.

The dated correction replaces the erroneous derived duration of 18037.3 seconds with the actual first interval and records the repair of escaped turn identifiers. Residual textual escape suffixes in historical entries do not independently establish a new clock or parsing failure.

After V20270101-04, actual Watchdog passes at 15:27:31.5274475Z, 15:27:45.6564395Z and 15:28:05.1402025Z establish successive intervals of 14.1289920 and 19.4837630 seconds. Later intervals ending at 15:28:27.6361067Z and 15:28:50.9293916Z are 22.4959042 and 23.2932849 seconds. All four are within the 30-second cadence. MAIN independently acknowledged the first two timely intervals at 15:28:16.6655186Z.

At the independent review snapshot, MAIN's correction baseline at 15:27:34.0287889Z and next full pass at 15:28:16.6655186Z establish one post-correction interval of 42.6367297 seconds, within 60 seconds. Subsequent owner readback found the actual full pass at 15:29:03.7670842Z, an interval of 47.1015656 seconds. These two post-correction MAIN intervals are within cadence. Warden's explicit full pass at 15:27:50.9427660Z is 208.9427660 seconds after authorization, within 300 seconds; the earlier changed-input check explicitly does not establish a full pass. Two post-correction Warden full-pass intervals are not established by this evidence. Later original evidence must be reviewed separately before closure.

No test, game launch, synthetic timing run or continuous monitoring was performed by this issue owner. Exact source observations and custody hashes are retained with the bounded operational handback. No missed pass is counted as completed.

## 2027-01-01 · Exec14 measured-recovery verification

Daybreak Recovery independently verified the three original clocks after the completed repair and review handbacks. A separate read-only reviewer recomputed the latest gaps and actual subsequent intervals. MAIN's 15:43:40 UTC Exec14 release accepts the timely-pair evidence only within its measured scope and retains independent Warden review before any overview closure. The later 15:44:34.0285984Z MAIN pass explicitly acknowledges Watchdog's two timely observations after the host-delay gap.

| Owner and cadence | Latest recorded gap or full-pass scope | Actual subsequent UTC instants on 2027-01-01 | Recomputed timely intervals |
| --- | --- | --- | --- |
| MAIN, 60 seconds | 15:35:35.6233821Z to 15:37:45.2460142Z was 129.6226321 seconds, excess 69.6226321 | 15:37:45.2460142Z, 15:38:27.3428358Z, 15:39:17.5786016Z | 42.0968216 and 50.2357658 seconds |
| Watchdog, 30 seconds | 15:42:51.2220407Z to 15:43:40.9573512Z was 49.7353105 seconds, excess 19.7353105 | 15:43:40.9573512Z, 15:43:49.4269460Z, 15:44:02.8916477Z | 8.4695948 and 13.4647017 seconds |
| Warden, 300 seconds | No overrun in the reviewed full-pass sequence | 15:33:34.7278712Z, 15:38:14.5748137Z, 15:41:57.1664983Z | 279.8469425 and 222.5916846 seconds |

These are actual full-pass timestamps, not planned deadlines, targeted checks or inferred observations. Watchdog's later actual passes through 15:44:31.5521862Z remain within its cadence in the retained snapshot. MAIN's more recent full passes at 15:42:54.8022087Z, 15:43:43.7084780Z and 15:44:34.0285984Z yield 48.9062693 and 50.3201204 seconds. The measurements support recovery after the recorded misses, with no claim of uninterrupted coverage.

Preserve every earlier failure: the five initial Watchdog excesses of 7.3390518, 8.2963382, 11.1357209, 8.3952094 and 4.3611272 seconds; its later 5.6399165 and 13.7120266 second excesses; and MAIN's earlier 4.6991806 second excess. The subsequent Watchdog pair after those earlier misses remains 23.5157643 and 27.5139776 seconds. The newest misses in the table are additional evidence, not replacements. Watchdog attributes its newest gap to a sleep returning after 43.6016 seconds against 6.5 requested; retain this as the operator's observation. The dated UTC-duration, escaped-identifier and Warden zero-excess formatting corrections remain historical evidence. They do not convert missed intervals into completed coverage.

The earlier canonical Warden proof gap is now resolved by actual later full-pass evidence. The issue's verification requirement for measured recovery pairs is satisfied at this retained snapshot and accepted by MAIN within that scope. Closure remains for Warden's independent check and MAIN's separately authorized overview decision; this verification append changes neither the overview nor the original repair and review records. Any newer observation belongs to its own dated evidence and must not be assumed from this result.

Exactly one approved verification start and one finish use the returned issue-bound baseline. The hidden executable matches SHA-256 445BA3000CF8CF13D8BE02AF59997A33980FDC40E9D0404E6F15E4F49C7EDDD2 and all 52 approved manifest inputs match before invocation. The generated carrier passes parse-only checking with zero errors; maximum prepared path is 102 UTF-16 units including the terminator against 260. Original page bytes and the reviewed operational snapshots are retained separately, with the original verification prefix and all three sibling pages preserved. No timing simulation, game, regression suite or continuous monitoring was performed for this phase. The phase receipt confirms the substantive record and its custody; the timing facts come from the original observations above.
