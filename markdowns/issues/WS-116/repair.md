# Repair

[Overview](README.md)

Server supplied the shared stored-slot event declaration required by the producer and recorder. The repair kept the existing selection and producer conditions.

### Public source and patch identity

The one-variant declaration delta in [game/server/live/mod.rs](../../../game/server/live/mod.rs) is identified by patch `73A5A2D933FF987A22A42D8550C90CB584C579343A9061C89939B3F98B68EF35`, reviewed source `3C0E59DA` → `CE934EF6`. It added `AuthorityFact::GamePlayerSlot` in the server module so the existing producer and recorder have a shared declared event. The declaration fixes the missing type at the composed build boundary while preserving the producer conditions. The compiled D97-B publication verified application of that declaration. The fixing commit is **Unknown**.
