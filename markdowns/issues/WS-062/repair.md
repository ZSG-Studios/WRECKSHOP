# Repair

[Overview](README.md)

The workflow now recovers the original admitted command and its owner before assigning or invoking a successor. MAIN reassigned responsibility on the same active turn. Dependent writes stayed pending until the original receipt was recovered.

## Source changes

The maintained recovery procedure is in [the WRECKSHOP workflow skill](../../../.agents/skills/wreckshop-workflow/SKILL.md) and [the team procedure](../../team.md#issue-recovery). The applied rule keeps the admitted invocation attached to the original attempt until its terminal is recovered. An empty buffered log does not authorize a duplicate invocation. Exact before/after identities for the original historical wording are Unknown.
