# Repair

[Overview](README.md)

Keep the LF-inclusive 8192-byte limit at the reader and validate the original row before publication.

## Source changes

The installed public callers are `tools/pipeline/domains/launch/trial_session.lua` (`D5319718…`) and `tools/pipeline/domains/gameplay/trial/binding.lua` (`7C8CA3A3…`). Both use `tools/pipeline/domains/gameplay/trial/selected_row.lua` (`19CA2543…`). The shared guard accepts integral lengths from 1 through 8192 and requires the trailing LF at `offset + length`. The producer refuses an oversized retained anchor before it freezes the selection. The original before-image identities of TB51’s candidate checks are Unknown.
