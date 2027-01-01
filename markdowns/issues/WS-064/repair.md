# Repair

[Overview](README.md)

The runner retained the build directory across workspace entry and selected the role-correct test image from the shared per-unit layout. Independent Validation reviewed source revision 3B43FC72, 45 callback controls and 24 artifact controls before the changed-role run.

## Source changes

The installed historical selected runner was reviewed at SHA-256 prefix 3B43FC72, following B0C6C5B6. The change kept the build-directory setting effective at workspace entry so dependency artifacts and the per-unit executable could be reused while each selected result remained role-specific. The maintained implementation is [tools/pipeline/domains/launch/trial_rust.lua](../../../tools/pipeline/domains/launch/trial_rust.lua). Its Cargo artifact check binds the selected image to the expected unit path. The current Lua runner has its own verification history.
