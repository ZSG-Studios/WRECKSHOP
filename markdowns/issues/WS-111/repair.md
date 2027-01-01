# Repair

[Overview](README.md)

Keep the ordinary Full entry point and bind the explicit fixture digest to the reviewed staged scenario and original Host.

## Source changes

The installed option is declared in `xmake.lua` and forwarded by `tools/pipeline/core/entry.lua`. `tools/pipeline/core/command_options.lua` (`ADD5BC62…`) restricts the option to explicit Full. `tools/pipeline/domains/launch/session.lua` checks the pinned scenario digest, and `tools/pipeline/domains/daybreak/full.lua` (`06FA886E…`) requires it for the reviewed FullDisplay selection. The historical TB64 before-image digest is Unknown. The inspected current session source is `9ABEA3CE…`; that hash identifies the current file, not a renewal of the historical Full admission proof.
