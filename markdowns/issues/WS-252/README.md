# WS-252 — Remove loaded Host session credential

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Daybreak

**Closed UTC** 2026-12-31

**Archive UTC** 2026-12-31

## Finding

A launcher interrupted during startup could leave provisioned session credential files behind. The finding tracked the Host session credential separately from general session cleanup.

## Repair and review

Daybreak designed and reviewed the Host-side change with Networking. The Host removes the session credential file immediately after loading it. The reviewed connection source was `6F313572`.

## Verification

The registered `loaded-session-removes-key-file` case passed in the non-diagnostic Windows `native-rust-server` suite, 188/188, result `2F9580B5`. All 512 source pins matched at closure. The proof covers successful load and removal. Interruption before the Host loads the credential remains outside that guarantee. These are historical results on the recorded inputs. Changes to the affected inputs require fresh proof of the corresponding check.

## History

- 2026-12-31 — MAIN selected removal after load and approved closure following Daybreak and Networking review.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
