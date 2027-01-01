# Repair

[Overview](README.md)

Coordination replaced line-prefix dependence with a section-anchored advisory lookup. The lookup preserves owner binding and distinguishes a failed terminal from actual release. Authorization and invocation checks remain separate. The installed helper and regression revisions were 2AA6E6E4 and 871D1D93.

## Source changes

The historical advisory and regression changes were installed at SHA-256 prefixes 2AA6E6E4 and 871D1D93. They identify the current workflow section instead of using a fixed line count and return advisory information tied to the original owner and release. The maintained [queue handoff implementation](../../../tools/pipeline/domains/scheduling/queue_handoff.lua) and [workflow scheduling cases](../../../tools/tests/suites/workflow-scheduling/suite.json) are the portable successor surfaces. The historical pass applies to the reviewed historical pair.
