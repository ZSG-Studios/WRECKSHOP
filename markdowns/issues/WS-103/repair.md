# Repair

[Overview](README.md)

## Original finding

Server review found three formatting differences in the prepared ordinary Full startup Rust source. The pinned formatter reproduced them.

## Correction

Startup & Selection formatted the source and regenerated the patch. Independent review matched patch FEEFEAEF and source 16806019, including the three formatting changes and an optional grouped-import trailing comma. Other patch sections matched byte-for-byte.

## Implementation references

The prepared source was `ordinary_full.rs`; the corresponding current public source path is `game/server/live/ordinary_full.rs`. The reviewed prepared patch is `FEEFEAEFDAE35798FB8BD87F520AC6503F31FE9134EC2BADB197CD07030FB646` and its checked source postimage is `1680601990349533437A5F4ECB2AAD5435C094EB2A4A3572326B2383F8625277`. The exact historical preimage is Unknown. The owner changed only formatting, including the optional trailing comma in the grouped import, and the closure is at prepared-patch scope.
