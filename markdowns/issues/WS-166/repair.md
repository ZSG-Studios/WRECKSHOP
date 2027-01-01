# Repair

[Overview](README.md)

The build receipt path needs a stable digest even when the original capture is empty. The repair handles zero bytes through the empty-content digest and still refuses an absent read. The original Xmake exception did not identify the supplying call site.

## Applied sources

On 2026-12-29 Tooling & Builds applied and MAIN reviewed two exact file transitions.

| Source | Preimage SHA-256 | Applied SHA-256 |
| --- | --- | --- |
| [files.lua](../../../tools/pipeline/domains/build/files.lua) | `FD8E4DE6479E353553EBBA11339D1C64139A3AF9B2DB5CE8CAC45806339159B4` | `B14709A9B07737BF6F420A11661468B41842A53BB5F1AE7CD42DC95CC3740DA0` |
| [common.lua](../../../tools/pipeline/domains/backlog/common.lua) | `35A782EF135AC0858C53E5B5F364A14732ECD0FB2BCB759CC2F54A9D259C06DC` | `42D76F9E724561753196891FF19C982C5D85CD1BD9688AD8243BD162DD2227E4` |

The helper returns the standard SHA-256 for an empty byte string. The engine input capture uses that helper for the diff and untracked listing so a clean engine is valid. An unsuccessful read remains an error and the index capture must still be nonempty. Both paths are guest package inputs, which is why the separate guest refresh followed.
