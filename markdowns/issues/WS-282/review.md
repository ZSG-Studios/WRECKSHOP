# Review

[Overview](README.md)

2027-01-01 · Core Shared checked call sites and performed source readback after installation. The only remaining `.form(` call in scope is `self.ledger.form` on the nested occurrence tracker. [Client input](../../../game/client/play/input.rs) and the [failed formation test](../../../game/shared/trial/cases/tests/failed_formation_preserves_the_unpaired_action.rs) still call `form_result`. Reinstating the sole deleted block reproduced the preimage SHA-256. The separate trial schema and feature profiles were outside the edit.

Independent review by J17 is pending after source handback. There is no independent verdict or execution receipt to credit yet.

2027-01-01 UTC · Independent source review passed on main at `eb71d7399093866ad031a41db1519c8a158bf0cc`. Formation recorded the replacement review accepted for the earlier J17 assignment. The installed [carrier source](../../../game/shared/trial/carrier.rs) SHA-256 is `8797EE51AA3C239823E8721424BAD2F0DF13BD7543F56F791BABD0C473C6A803`. The diff removes only the unused `TrialSource::form` projection. Production and focused test callers use `form_result`, and its call to `OccurrenceTracker::form` and saturating failure count remain intact. No additional source repair was identified. The failed-formation and three role schema and segment selectors in [verification](verification.md) still need Windows offline execution under MAIN release.
