# WS-282 — Remove the unused trial formation wrapper

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Integrated pending offline verification

**Owner** Core · Shared

**Next** After the independent source review and MAIN release, verify the failed-formation case and the three trial schema profiles on the installed carrier source.

## Finding

The optional `TrialSource::form` projection was unused on the Windows Stage 1 source baseline `eb71d7399093866ad031a41db1519c8a158bf0cc`. It duplicated the formation call and discarded its typed error. No product failure was observed from this unused wrapper.

## Repair and review

Removed only the wrapper from [trial carrier source](../../../game/shared/trial/carrier.rs). The active `form_result` path still calls `OccurrenceTracker::form` and increments formation-failure accounting on an error. The installed SHA-256 is `8797EE51AA3C239823E8721424BAD2F0DF13BD7543F56F791BABD0C473C6A803`. Source readback recreated the exact preimage by restoring just the deleted block. J17 independent review is pending.

## Verification

Caller search found no invocation of the removed wrapper. The existing client formation path and its tests still use `form_result`. No tests ran. The decisive proof is the registered failed-formation case and the existing client, incompatible-client and server schema/segment cases listed in [Verification](verification.md).

## History

- 2027-01-01 · C22 identified the unused projection. The subsequent source release removed it from the single assigned file and preserved the original formation and accounting path.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
