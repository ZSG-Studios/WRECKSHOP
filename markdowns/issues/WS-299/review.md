# Review

[Overview](README.md)

2027-01-01 · Independent review is pending. Verify the exact directory and roster grammars, identity and state joins, cap behavior, and compatibility with legacy fixtures.

2027-01-01 — Independent review of roles.lua (BAF75CDA), turn-stale-roster.lua (ABFF633B), intake (DB2C5424), queue handoff (C94DB454), common and turn fixtures (F032973A, 45848640) and suite A1263E6D found two gaps. The first cell alone could cause a malformed row to be skipped as a separator. The fixture did not check pool metadata or demonstrate that an invalid row suppresses a valid specialist. Return both to MAIN for repair and renewed review.

2027-01-01 — The same independent reviewer confirmed the restored assignment and verified roles 88E1273C, roster case 4BA3574F, handoff 5AB6FF67, intake 98641372, recovery case 44018A20 and scheduling guide D5E32939. The full separator and header checks address the skipped row. Direct pool assertions and a valid neighboring specialist make the refusal observable. Recovery needs fresh evidence and honors a recorded denial. Include dispatch-thread to check the completion guard. Source review passed for focused execution.
