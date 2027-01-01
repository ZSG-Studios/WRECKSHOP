# WS-198 — Complete the launch fixture inventory mirror

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Test Infrastructure

**Closed UTC** 2026-12-30

**Archive UTC** 2026-12-30

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

The Stage 1 inventory mirror listed ten launch fixtures while the registered suite had thirteen. It omitted `selected-row-envelope`, `contact-host-revalidation` and `selected-original-acceptance`.

## Repair and review

Test Infrastructure updated `stage.lua` to mirror all thirteen entries in registered order, retaining eight nested and five direct fixtures. Addons independently checked `75B8FE99` against suite `DEAC9030` and the deliberate row-removal control.

## Verification

Ordinary Windows run `F8DDB510`, master `6A54AC52`, passed the 94-case discovery selection `6D3144AA`. Its exact `stage1-fixture-case-drift` leaf `921E24E8` passed. The negative control removed a row and checked the resulting mismatch.

## History

- 2026-12-30. Source-confirmed finding recorded at 18:03 UTC. Warden closed it at 18:42 UTC on the registered discovery proof.
