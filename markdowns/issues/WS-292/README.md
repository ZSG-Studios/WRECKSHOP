# WS-292 — Duplicated client and server diagnostics wire assertions

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Review

**Owner** World and Physics, with J05 independent review

**Next** After J05 reviews the installed source and MAIN releases verification, run the three existing diagnostics wire selectors in both Windows native Rust role suites.

## Finding

Three client and server diagnostics wire test pairs had byte-identical bodies on `eb71d7399093866ad031a41db1519c8a158bf0cc`. The pairs independently registered the same full-width peer identity, ambiguous peer, and script-load expectations, so an assertion change required editing both role files. No runtime failure was observed in this maintenance review.

## Repair and review

World and Physics moved each common body into its existing test-only parent and kept the six role-specific files as named test entry points. The original feature gates, Windows debug gate for script load, fixture values, and expected bytes were preserved. Owner source comparison and the scoped whitespace check passed on 2027-01-01. J05 independent review is pending on the exact postimages listed in [Repair](repair.md) and [Review](review.md).

## Verification

The six registered Windows role and selector combinations remain pending a reviewed MAIN release. They must execute through their existing production wire encoder with their original role feature sets and exact byte expectations. The [Verification](verification.md) record lists all six combinations and the acceptance conditions. No compilation or test result exists for these changed inputs.

## History

- 2027-01-01 · World and Physics confirmed three identical client/server pairs, integrated the test-only extraction locally, and compared the resulting bodies and gates against the original revision.
- 2027-01-01 · Canonical record opened for independent review and subsequent focused verification.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
