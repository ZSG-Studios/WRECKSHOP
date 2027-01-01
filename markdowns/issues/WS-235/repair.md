# Repair

[Overview](README.md)

The correction preserves the earliest supported failure reason across session preparation, provider calls and role startup. Earlier reviewed code was returned when later failures could displace it.

## Applied repair — 2026-12-31

Client applied the repair along `tools/pipeline/domains/launch/session.lua` and `tools/pipeline/domains/launch/contact_clock.lua`. The retained Shared review pins `tools/pipeline/domains/launch/reason.lua` at `C0E6F5CD`. The role control in `tools/pipeline/domains/launch/role_checks.lua` was read back from `B39E3AF0` to `C7965FD8`. Testing & Validation later registered the control case at `9713D3F5`. The earlier role result stayed on the old bytes. The exact before/after identities of the final preparation and contact-clock source are Unknown in this record. Use the accepted batch and its pins for the final proof.
