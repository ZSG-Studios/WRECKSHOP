# Verification

[Overview](README.md)

2026-12-31 — Control EE5F4201 distinguishes the former 500 ms wait and removal of the margin. The ordinary suite covered eight stop paths. A blocked Host error stream falls outside that bound. The suite result does not measure such a stall.

## Recorded results

Ordinary native-rust-server 91F93997 passed 188/188, result 2F9580B5, with 512 matching pins. Eight cases covered draining, no child, earlier exit during cancellation, stop after session fault, worst-case wait, crash during stop, death during load and waiting only for a closed pipe. Review 82FA0F4E records the scope.
