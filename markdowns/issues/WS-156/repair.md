# Repair

[Overview](README.md)

On 2026-12-29, Dependencies added one feature edge from the Windows client to the already-pinned optional JSON dependency in [game/Cargo.toml](../../../game/Cargo.toml). The reviewed manifest moved from `4B7B77E2` to `8EE89B40`. The lockfile and the existing server feature edge were preserved.

## Source changes

Applied in [game/Cargo.toml](../../../game/Cargo.toml), in the `client` feature list. The reviewed file moved from SHA-256 `4B7B77E23FBC56FCAAB62AD96FD929A55F69D4BE4D25D64C045C73EABA098FFF` to `8EE89B402D9B4B5C671FE63B050C44405B6C26959BED63441C137B101CAEF3F6`. The isolated manifest addition was:

```diff
+    "dep:serde_json",
```

The public checkpoint `dca92ed003215a5b0d636b6ec38d0a2bb7827043` carries that feature entry in manifest blob `6ba688bdc442ff8f38ffe69f5fb90ae4118bd5ef`. No launcher script change was required for the missing feature edge.
