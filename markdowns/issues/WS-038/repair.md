# Repair

[Overview](README.md)

2026-12-29 record. Voice removed the blanket count hold. Ownership conflicts and dedicated performance quiet still apply.

## Source changes

Applied historically. `tools/windows/validation-lifecycle.ps1` changed `89EAA89B` → `9581E77D0C4E519C981F796FDCE53976DFD722D2A1F2489483C4E344AD3F507E`; `tools/tests/validation-lifecycle.ps1` changed `C49BC095` → `E2480B987B24871740091C468B43C37D401DF6736BB36441A93298968F5F7775`. Removed the blanket slot count check, kept per-slot ownership and capacity checks, and adjusted lifecycle expectations. Exact historical guide pre/post identities: Unknown.
