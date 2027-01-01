# Repair

[Overview](README.md)

**2026-12-30.** The evidence inspection workflow now requires full cmdlet names and descriptive helpers. The repository guide records the rule. Coordination reviewed readback templates for alias collisions. The separately restored inventory matched `4FF41E39`. The lost trial summaries were never reconstructed.

## Source identities

- [Evidence-first repairs](../../../AGENTS.md#evidence-first-repairs) records the applied rule for full cmdlet names, literal paths and descriptive noncolliding helper names. The historical guidance readback is `BC566B5E`. The original helper's public source and before/after commit identities are Unknown.
- `tools/tests/expected.json` was separately restored and verified at `4FF41E39`. That restoration is not a readback-helper change and does not recreate the missing summaries.
