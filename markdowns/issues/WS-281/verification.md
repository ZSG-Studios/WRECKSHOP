# Verification

[Overview](README.md)

2027-01-01 · The failed original B22 selection 8253E820 observed zero case completions. Inside it, changed-pending and exact-pending produced closed terminal records; existing-output exited 2, emitted AlreadyExists, and lacked a normal terminal after recorded observation error 5. Its failure receipt establishes drainage and empty post-stop job without supplying the missing terminal.

2027-01-01 · Ordinary Windows run `39FA6845-2C6E-4192-839B-F5B4D785AA36` passed 3/3 on master `7BF7F1B7`. Both census controls passed on harness `F2399263`. After an image query denial, the census accepted a confirmed exit and refused an unproved exit. All 530 source entries matched the 180 distinct inputs at postflight.

`pin-publication-requires-exact-pending-bytes` passed all three arms. Changed pending bytes returned native/supervisor exits 2/1 (`Other`), exact bytes 0/0 and existing output 2/1 (`AlreadyExists`). All three terminals recorded complete accounting, closed streams and empty jobs. Existing output retained the exact published bytes `810F2CF4`. Pending and stage bytes stayed unchanged.

This covers the original failing selector and two of the 24 previously unstarted selections. The other 22 remain separate, including the three observation-failure controls. The original Windows error 5 call site remains unconfirmed.

## 2027-01-01 · Remaining observation controls and joined scoped proof

Under the exact B16-W281-PARSE and conditional B16-W281-CHECK releases, Daybreak Startup executed the three outstanding observation-failure selectors once through the ordinary offline Windows x64 route. The parser passed 131/131 files with all three syntax controls; report SHA-256 840A0BC08EA576A2416C4CAD43C409C3DFF63CFF1AED4E7428C83E12EEB1FA5D. Both hidden carrier originals exited zero with drained streams and no new windowed processes.

Run 2F45ECDD-087F-4903-8B37-54374C499A66 finished at 15:45:13 UTC with three passing selections. Master SHA-256 is 8DA1B86B91273EA86CD3AB4436E93243F25FD3F00EC85117A40412078CE24DB3; plan SHA-256 is 4507BB2CC5D206CA21BBDC585EAA46ACE716FFA99D352B8DD256A6E9F850BFB6. Carrier terminal SHA-256 E2795B62A38B78685E545CF0A0BB2EEA9FA25D6F3461F3E01D38AD02F5BD520B records exit zero, complete stream drainage and zero new windowed processes. Every selection requested, observed and completed exactly its one named case. Original source receipts contain 531 rows covering 179 distinct paths; every current hash matched at postflight. The 180-path conservative preflight inventory also included the unselected publication Lua fixture, so it is not reported as 180 executed source paths.

Each native execution recorded one exact libtest pass, a successful compiler-artifact and build-finished record, matching original Cargo stdout/stderr digests and actual harness SHA-256 44346AC3E39AC339ADAE3EE6B38C390CE39551768EC8A3E5E2E5836579F56669. The commands used offline locked Cargo, the existing native launch manifest, a fresh run-local target, exact filter selection and one test thread. No game, role image or runtime supervisor launch is part of these receipt-construction controls. The longest actual generated file path measured 245 UTF-16 units including the terminator, within the 260-unit route limit.

| Selected case | Observed contract | Verification SHA-256 | Native execution receipt SHA-256 |
| --- | --- | --- | --- |
| observation-failure-job-accounting-on-drain-failure | Original error 5, successful stop and empty-job accounting survive a failed drain; drained=false, cleanup_failed=true and started=3 remain exact. | 7FFCA40AF86A02B6308CA25B88DDDD74043746382F37CD1D0F3C0ED81C71AF9D | 72289D47B9973BB619EA01FAC481ADD22D23B8D28D3412EFCFFFC7720372C2C1 |
| observation-failure-first-error-precedence | Stop error 32 does not replace original error 5; stop_succeeded=false and cleanup_failed=true remain exact. | DEAC26276B07E3DBE6511F8AC717848BCD0446BE7D089D4014798F82AE41C47E | 66B04B0DFD1D6061C09D4A61184D6DE661DAF1812F2E527F679BC83E05F8CFA3 |
| observation-failure-unavailable-job-accounting | Unavailable accounting remains absent; no empty-job or started count is invented. | 005D70F8F8DF507D8BDA6F6343C03432B34BDF4C7A9FA42A035ADC5EFCCFA0B6 | 4D9BD190BA862D6CBEE8D1CB7C8C70C2B386C86453BD4DDDA041DE3989D4C9D1 |

The independent retained-evidence reviewer matched the new master, selections, exact filters, harness, streams and current input hashes. The earlier 39FA6845-2C6E-4192-839B-F5B4D785AA36 master remains byte-identical at 7BF7F1B7247913B5C3C1A19F261ADD03B7A60C59F5D993F1A7272481842CC703, and all 180 distinct inputs from that retained census/publication proof still match current files. Its two census controls and three-arm publication case retain their separate execution and cleanup credit. Together, those three previously passing selectors and these three new passing selectors establish all six controls named for this repair. The three publication arms are one selected case, not three extra selection passes.

The original Windows error-5 API attribution remains Unknown. The earlier failure and its missing terminal are preserved. The other unrelated B22 selections receive no new credit; this result establishes the bounded census, publication and observation-failure repair proof. Warden's independent overview checkoff remains separate from this verification phase record.
