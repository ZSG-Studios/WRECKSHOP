# WS-249 — Attribute slow worker startup to measured phases

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Pending live verification

**Owner** Addons & Experiences
**Next** After MAIN releases an eligible EarlyMovement original, join measured worker phases to the same accepted Ready and Loaded attempt and obtain repeat-under-load evidence.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

A worker start took 9,958 ms against the 10 s startup limit in a retained 2026-12-28 run. Other starts took 0.15 to 0.26 s or 2.6 to 10 s; the slow part is not identified. Read from retained logs by Addons & Experiences.

## Repair and review

The installed [supervisor](../../../game/runtime/supervisor.rs) at 888F9567 emits a `worker_start` line with spawn, handshake, load and attempt-total durations in nanoseconds. Accepted Ready separately records the original instance, Loaded module digest and duration through Host readiness publication. The Client adds an early Worker start. The parser-only prestart and Host-to-Worker startup are separate measurements and require separately bound originals. The launching image and worker image are also separate subjects.

Historical data put nearly all of the 9,958 ms before handshake; compile and instantiate took at most about 13 ms. Unoptimized worker-file hashing was suspected to explain about 3 s, a delay no longer seen with newer files. About 7 s of the original event remains unexplained, and newer files still showed an additional 3 to 5 s on some starts, with a worst reported 4,966 ms. A fresh server-image process took about 10 s in DIAG-START and supports investigating slow first process start. Its use as an explanation of a Worker startup remains a hypothesis. The dominant phase of the original slow start is Unknown.

## Verification

- The retained proto2 original reports 9,957,697,100 ns through Ready, rounded in the intake to 9,958 ms against a 10 s limit. Other historical starts ranged from 0.15 to 0.26 s or 2.6 to 10 s. The historical record supplies no qualifying same-attempt phase/Accepted Loaded join. Its slow start was ruled out as the cause of the [WS-144](../WS-144/README.md) failure.
- The closed EarlyMovement normalizer fixture passed its scoped executed-bytes checks (master 9F73571F, case 08959B34). Independent source review matched the accepted instance/digest, worker PID/incarnation and original completion. It leaves native startup durations unverified. The strict timing readback checks the exact phase sum and keeps the Ready publication remainder separate.
- Next decisive check, after MAIN releases an eligible current ordinary EarlyMovement original from the existing rows 2 and 4 group: keep the boot/start evidence enabled, then bind the original Host attempt and sealed stderr to the same Worker PID/incarnation, accepted Ready/Loaded instance and module digest, worker lifetime and retained completion. Require a measured current startup below 10 s, with exact phase counts preserved and repeat-under-load evidence where required. Use the existing closed normalizer and strict readback once on each eligible original. Row 2 is diagnostic. Missing, crossed or partial originals remain unavailable. Retain any late result and its original scope.
- The current qualifying live startup and independent closure verdict are Unknown.

- First196-E finished on 2027-01-01 at 09:08:31 UTC with 196/196 ordinary Windows x64 passes (master C4E02837, selection 71DC4A91, harness 793893CD). Exact leaves 97E90246 (phase report), 6005BAEC (original accepted Loaded), C2CED6F8 (deadline equality and late refusal), and 1299250A (slow report after timely Ready) passed. The selection pins supervisor 888F9567, server live module 6800CD9D and recorder 0498AE78, which match installed source. Current standalone offline movement leaf 6642A45C (movement verdict EBC82760, 61 controls) corroborates the executed-bytes reader. The old nested case 08959B34 remains evidence for its own source vector. Neither fixture supplies genuine current startup timing. The qualifying closed EarlyMovement original must supply same-attempt integer Ready duration strictly below 10,000,000,000 ns, matching Accepted Loaded, original worker identity and phase records where present. Keep unobserved phases unknown and repeat-under-load open.

## History

- 2027-01-01 13:45:03 UTC — Closed Windows receipt readback recorded above; live verification remains pending.
- 2026-12-28: retained run `2026-12-28_18-14-06-s1-proto2` recorded the 9,958 ms Worker startup. Earlier intake called for diagnostics and keeping the boot trace on in the next live run.
- Later diagnosis recorded the likely unoptimized hashing portion, the unexplained remainder and the newer 4,966 ms worst sample. Addons added per-attempt timing. DIAG-START measured about 10 s on a fresh server image. The early Worker start was added by Client.
- 2027-01-01: the original EarlyMovement fixture and source review established an exact readback route for real originals. The prior diagnostic measurements remain in scope only for their original subjects. J37's current live evidence review retains the qualifying current Ready/Loaded startup requirement.

### Prior register intake

A slow first process start is a likely cause (DIAG-START: about 10 s on a fresh image, measured on the server image, not the worker). Client adds an early worker start. Open for measured starts in a live run. Earlier: NEEDS DIAGNOSIS. Retained logs put nearly all of the 9,958 ms before the worker's handshake; compile and instantiate took at most about 13 ms. About 3 s was probably unoptimized hashing of the worker file, not seen with newer files. About 7 s is unexplained, and newer files still show an extra 3 to 5 s on some starts (worst 4,966 ms). Addons adds a `worker_start` timing line. Closes on measured starts from a live run. Earlier: NEEDS DIAGNOSIS. Keep the boot trace on in the next live run. The 9,958 ms start is run `2026-12-28_18-14-06-s1-proto2`; it is not the cause of WS-144.
