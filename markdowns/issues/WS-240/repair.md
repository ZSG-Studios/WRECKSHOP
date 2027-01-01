# Repair

[Overview](README.md)

Testing & Validation supplied the missing byte helper to the Foundry path and changed process handling to avoid the poller implicated in earlier failures. The underlying poller cause is Unknown.

## Applied repair — 2026-12-31

Testing & Validation applied the helper and process-route correction in `tools/pipeline/domains/rendering/foundry.lua` and `tools/pipeline/domains/rendering/foundry_process.lua`. Their closure identities are `2C0553A1` and `35CAF2D8`, respectively. The pre-repair digests are Unknown. Those reviewed source identities distinguish the missing byte helper fix from the still-unknown poller cause.
