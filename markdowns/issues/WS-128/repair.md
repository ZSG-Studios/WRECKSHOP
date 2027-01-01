# Repair

[Overview](README.md)

DEP21 used a fresh scope and the actual process result. MAIN identified the scope error, and RQ89 independently bound the replacement results to the corrected run. An audit of the other exact initializers found no matching use of the faulty pattern.

## Source changes

DEP21 removed the runner-local exit-status initialization so the runner could observe the Lua child's actual exit. Inert controls observed a false 1 from a native exit 0 before the deletion, and actual exits 0 and 7 afterward. The applied recovery used an isolated runner (CD14414578E2B11BD200BFE18E24BD73DED387C831C2F51BF37D877CC583644D). There was no tracked script change in the recovery. The original runner source hash and a public repo-relative path for the isolated runner are unknown.

## History

- 2026-12-29 08:58:59.588 UTC — DEP20 failed before role dispatch.
- 2026-12-29 09:00:30.466 UTC — Status control passed.
- 2026-12-29 09:01:27.990 UTC — Role graph exited 0, 148.402 seconds after the original failure. World checks exited 0 at 09:01:58.539 UTC.
- 2026-12-29 09:10:19 UTC — Recorded closed.
