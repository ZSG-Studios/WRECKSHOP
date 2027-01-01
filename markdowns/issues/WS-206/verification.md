# Verification

[Overview](README.md)

2026-12-31 — The startup selection completed 40/40 in order. Terminal 25974EBD recorded exit 1 in 43 ms, zero stdout bytes and 37 stderr bytes. The error identified experiences/blank as a link. The restored manifest matched 0B906036 and the temporary target was gone. The four build results belong to master B3A7557C.

## Recorded results

Run 1B10050D passed record-link 70D82B85, compile-linked-toolchain BC356257, compile-linked-linker 3014FB58 and install-replaces-unrecorded D997EC42. Startup BE8F584A passed 40/40, master FA5D0B06, linked-package 04E500DD. Client exit 1 with the intended link refusal and terminal 25974EBD distinguished rejection from setup failure. The plain directory was restored with original bytes. Target checks were asserted, not separately logged.

## 2027-01-01 · E rerun confirmed the closure condition

Both original runs used the ordinary offline Windows route and completed their selections in order. The before and after input manifests matched at 864FE812.

- Build-target run `EF74EA6A-A13D-450B-84F7-876545B5F603` passed 91/91. Master 81457B21, selection 2FB530F2 and outer terminal 83C4B292 matched the retained receipts. The outer process exited zero with drained streams at 00:10:28.1247881 UTC. The four link results were record-link 31C99FC3, compile-linked-toolchain 946CCD1A, compile-linked-linker 580DC5D0 and install-replaces-unrecorded CE62B30E.
- Launch-startup run `37334513-520A-4E2B-8A1B-BFDA37CDDCC8` passed 40/40. Master 52FA55EE, selection DD72A944 and outer terminal 8F4A42DD matched the retained receipts. The selection pinned launch/process.lua E5ED94C6 and ancestry_fixture.lua B937675D. The linked-package result 41918543 passed with the expected client exit 1. Child terminal 5214C511 recorded complete accounting, closed streams and an empty job. Stderr 38E61651 identified experiences/blank as a link. The outer process exited zero with drained streams at 00:37:17.0076206 UTC.

The startup terminal completed MAIN’s December 31 condition on January 1 UTC. The later F results are recorded in the overview history.
