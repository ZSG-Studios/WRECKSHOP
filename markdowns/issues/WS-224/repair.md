# Repair

[Overview](README.md)

2026-12-31 — The Windows launch path applies process confinement before the worker begins its normal work. The registered repair also addressed the outstanding restriction on additional active processes.


## Applied change references

The closure records establish application of the changes below. The historical landing commit and exact original diff are Unknown. Recorded source hashes identify the reviewed bytes and do not identify a new verification run.

| Repository path | Applied change or coverage | Recorded identity |
| --- | --- | --- |
| `game/runtime/addon-worker/src/job.rs` and `game/runtime/supervisor.rs` | Applied Windows worker confinement and controlled shutdown. The follow-up closed the outstanding process-count restriction. | Earlier reviewed job file `410776F5`. The later accepted pair was `job.rs` `14C45D0C` and `supervisor.rs` `888F9567`. Exact pre-repair identities are Unknown. |
| `game/runtime/cases/supervisor/a_confined_worker_is_bounded_and_ends_with_its_job.rs` and `tools/tests/suites/native-rust-server/cases/a-confined-worker-is-bounded-and-ends-with-its-job.json` | Native Windows case and registration cover the bounded worker lifecycle. | The CLI measurement remains separate evidence for its exact Windows inputs. |
