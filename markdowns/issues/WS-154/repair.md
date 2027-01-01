# Repair

[Overview](README.md)

Toolchains reconstructed the 2026-12-29 invocation order from the closed records. The earlier queue read occurred before dependency resolution and launcher preparation, with no final re-read or check of the concurrent layout failure. The corrected sequence handles each named command separately and combines the current release decision with authoritative peer outcomes. A failed or ambiguous peer outcome cannot be carried forward from an earlier successful preflight.

## Source changes

The maintained public instructions are in [markdowns/team.md](../../team.md). The public guide checkpoint is `f3245c0151c834cd24377821fd1f4778126f0954`. The verified script change was in the operational launcher at revision `58D24197`: check the required named release and refuse absent, completed or withdrawn authority before output creation. That revision was used by GATE-154. An immutable public script path and the exact preceding launcher digest are unknown; operational script material is excluded.
