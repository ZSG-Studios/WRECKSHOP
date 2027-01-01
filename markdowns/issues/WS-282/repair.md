# Repair

[Overview](README.md)

2027-01-01 · Applied on `eb71d7399093866ad031a41db1519c8a158bf0cc` in [game/shared/trial/carrier.rs](../../../game/shared/trial/carrier.rs). Before SHA-256 `9D66E695CA10F7230300DDFD1BB0FD8BA2CF9AD84D9AB34A948DFFE8C6AC8A80`. After SHA-256 `8797EE51AA3C239823E8721424BAD2F0DF13BD7543F56F791BABD0C473C6A803`.

The unused wrapper called the fallible factory and converted its result to an option. Removing it keeps one formation factory at the carrier layer and preserves the observation error at its real call sites. There were no caller edits.

```diff
-    /// Alternative projection of the same call. Use exactly one factory per offer.
-    pub(crate) fn form(
-        &mut self,
-        event: u8,
-        intent: InputIntent,
-        confirmed_tick: u64,
-    ) -> Option<FormationRef> {
-        self.form_result(event, intent, confirmed_tick).ok()
-    }
-
```

[OccurrenceTracker::form](../../../game/shared/trial/occurrence.rs) remains called through `form_result`. The existing success/error handling and saturating count are byte-identical to the preimage.
