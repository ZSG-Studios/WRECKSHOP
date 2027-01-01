# WS-164 — Terminate offline setup traversal at the filesystem root

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Toolchains and Tooling & Builds, with MAIN admission and Packaging review

**Closed UTC** 2026-12-30

**Archive UTC** 2026-12-30

## Finding

Offline Windows setup exited before any package or build work. A parent-directory walk reached the root and Lua tried to take the length of a missing parent.

## Repair and review

Three termination guards were added for directory traversal. MAIN independently reviewed the guards and recorded a passing diagnostic setup. The setup and Cargo boundary checks retained the missing-parent guard.

## Verification

The ordinary primary Windows x64 offline setup exited 0. Packaging independently matched input capture `606E532E`, stdout `3F55E805`, empty stderr and installed toolchain fingerprint `4D83A9E9`. Warden scoped closure to those released inputs. Packaging identified five subsequent input changes, so the old receipt provides no equivalence for those changed inputs. Isolated cold bootstrap was verified separately under [WS-163](../WS-163/README.md).

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## History

- 2026-12-29 — The original failure occurred at 19:32 UTC. The diagnostic setup passed at 19:39 UTC and proved the traversal repair only.
- 2026-12-30 — The ordinary setup completed at 15:43 UTC. Warden closed the ordinary setup obligation at 15:49 UTC.
