# Repair

[Overview](README.md)

2026-12-29. The original preflight relied on the previous grant. Startup & Selection moved the hold and release check to the immediate invocation boundary, retaining the separate current-input checks. The later ordinary run supplies the regression evidence.

## Applied change and source references

The repair moved authority validation to the immediate startup invocation boundary. The operator checked the current hold and release after earlier preparation and before starting the command. The later original run shows the signed outcome of that applied procedure. The public counterpart is [Invocation check](../../team.md#invocation-check).

The immutable comparison is the original post-hold receipt `8D121D7A` and the repaired-boundary operator receipt `C9F44CF1`, with master `C1DF2768` and exact run `7C55F06F-6185-49F1-86A0-BC8A3312057F`. A reviewed application-source diff or exact historical operator script path is **Unknown**. The later change to `tools/pipeline/domains/build/target_cargo.lua` applies only to reuse of the affected fixture input, rather than to the documented start-boundary correction.
