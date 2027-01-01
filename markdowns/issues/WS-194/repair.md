# Repair

[Overview](README.md)

Testing & Validation corrected the P1 classification boundary for known background activity using context supplied by Workflow Coordination. The corrected decision still refuses activity whose role or ownership remains ambiguous.

### Applied script change

Testing & Validation adopted classifier source `E0AE944896907463C987B1A1E916365551726A313D542356FC8FE7FA77098905` for P1 after Workflow Validation’s 2026-12-30 review. The original refusal and the reviewed control identify the change in behavior. The corrected screening admits the reviewed scoped activity and still refuses uncertain ownership.

The historical change was delivered through operating scripts. Public repository-relative script path, publishable preimage identity and public diff: Unknown. Subsequent P2 corrections are separate and the P1 source identity does not establish their implementation or terminal result.
