# Repair

[Overview](README.md)

2026-12-29 record. The paired reader moved to the reviewed trace and normalized verified dictionary shape with case-alias refusal.

## Source changes

Applied at the historical supplemental reader scope. The public trace dependency `tools/live/trace.ps1` changed from reviewed `8DFF7176` to `40568DA61995D710D2F9354E85B0104A746F43B6D708E1A5475B34EC7EB5415C` for the first integrated repair. Only the trace decoder function changed in the comparison. The companion updated its pinned dependency and normalized decoded dictionaries while refusing case aliases. The later caller tracked the superseding trace after review. A published repo-relative path and public commit for the supplemental caller changes are Unknown.
