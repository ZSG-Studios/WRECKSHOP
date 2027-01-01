# Repair

[Overview](README.md)

The installed [supervisor](../../../game/runtime/supervisor.rs) at 888F9567 emits a `worker_start` line with spawn, handshake, load and attempt-total durations in nanoseconds. Accepted Ready separately records the original instance, Loaded module digest and duration through Host readiness publication. The Client adds an early Worker start. The parser-only prestart and Host-to-Worker startup are separate measurements and require separately bound originals. The launching image and worker image are also separate subjects.

Historical data put nearly all of the 9,958 ms before handshake; compile and instantiate took at most about 13 ms. Unoptimized worker-file hashing was suspected to explain about 3 s, a delay no longer seen with newer files. About 7 s of the original event remains unexplained, and newer files still showed an additional 3 to 5 s on some starts, with a worst reported 4,966 ms. A fresh server-image process took about 10 s in DIAG-START and supports investigating slow first process start. Its use as an explanation of a Worker startup remains a hypothesis. The dominant phase of the original slow start is Unknown.

## Source changes

Applied Host observation: `game/runtime/supervisor.rs` at 888F9567. The `worker_start` record exposes spawn, handshake, load and total durations in nanoseconds for the matching PID and incarnation. Accepted Ready carries Loaded identity and a separate publication duration. The Client early Worker start is a separate change. Its historical path and per-file before/after hashes are unknown. The diagnostic joins provide attribution for eligible original evidence; they do not establish that the old latency was repaired.

## History

- 2026-12-28: retained run `2026-12-28_18-14-06-s1-proto2` recorded the 9,958 ms Worker startup. Earlier intake called for diagnostics and keeping the boot trace on in the next live run.
- Later diagnosis recorded the likely unoptimized hashing portion, the unexplained remainder and the newer 4,966 ms worst sample. Addons added per-attempt timing. DIAG-START measured about 10 s on a fresh server image. The early Worker start was added by Client.
- 2027-01-01: the original EarlyMovement fixture and source review established an exact readback route for real originals. The prior diagnostic measurements remain in scope only for their original subjects. J37's current live evidence review retains the qualifying current Ready/Loaded startup requirement.
