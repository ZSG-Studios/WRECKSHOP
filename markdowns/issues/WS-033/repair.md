# Repair

[Overview](README.md)

Engine Suites included the transitive role launcher in the aggregate before/after input snapshots and preserved the matching standalone receipts.

## Source changes and identities

The historical aggregate added the transitive `tools/live/roles.ps1` input to both snapshots. Its recorded SHA-256 was `DDCE935ECA8F769D4CEF119C07DB3348B8D95F437E5CB34735C873E27C376444` on revision `514206316272f87f36adf7be711e82b1d9e206b3`. The captured file itself was not the repair. A tracked before/after patch to the snapshot collector is Unknown. Applied scope was fixture input capture.
