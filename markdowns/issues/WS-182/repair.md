# Repair

[Overview](README.md)

**2026-12-31.** The Foundry producer writes the exact two-entry digest receipt only after export and successful add-on teardown. The consumer verifies both installed GLBs, the original receipt and staging. The GLB reader rejects duplicate object keys, nonfinite numbers and invalid fixture references on the bytes it hashes. The ordinary route avoids the failing process poller.

## Source identities

- `tools/foundry/validation/foundry_glb.py` (`2215196E`), the Foundry GLB checker (`DD3A11DC`), source wheel-chock fixture (`C0F85EB1`) and interrupted-export fixture (`EBA96F4F`) are the reviewed correction set. The producer verifies its outputs after successful teardown before writing the two-entry receipt. The reader verifies the digest against the parsed bytes.
- `tools/pipeline/domains/rendering/foundry.lua` owns the collector-side artifact check. The exact final script revision covering the closure and original preimages is Unknown. The retired operator's patch is historical.
