# Repair

[Overview](README.md)

On 2026-12-30, Native Guests corrected keyed JSON receipt access in the wrapper. It now keeps native and wrapper exit results distinct, binds the same-run worker and guest, and identifies an ordered ABI or stream discrepancy without losing the original terminal outcome. The earlier native pass with wrapper exit 1 remains intact.

## Applied source

The applied repair was in the historical verification operator: decode receipt objects by key, retain the original native exit, and record a separate wrapper exit if postflight fails. Reviewed inactive successor identity `3FC3B4EC23C04330E05A249975997A85C2FB51DCF199FE0A07201A583A0F3C8D` describes that correction. An independently matched public repo-relative operator file or final installed diff is Unknown; the original ordinary producer result remains the execution authority.
