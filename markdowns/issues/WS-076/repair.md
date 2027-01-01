# Repair

[Overview](README.md)

## 2027-01-01

Bind the authored wake and fence to each committed step and preserve the previous application across batched fixed updates. The scheduler refuses a missed exact tick.

## Applied source and scripts

- [game/server/sessions/presentation.rs](../../../game/server/sessions/presentation.rs), checked applied SHA-256 F2819D0534795808BCF9E0D991124426EA6F185038692D6182180E4DA2AC8EBE.
- [game/server/live/mod.rs](../../../game/server/live/mod.rs), checked applied SHA-256 6800CD9DB1F2653B7CFB8CA52519309B253236AD0F05F703149F8B160334DCFC.
- [game/server/sessions/cases/presentation/full_display_schedules_only_at_the_authored_trigger_with_actual_prior_application.rs](../../../game/server/sessions/cases/presentation/full_display_schedules_only_at_the_authored_trigger_with_actual_prior_application.rs), checked applied SHA-256 1B94C18250789B891DD4D0240F355D47B2EF1000BB9BFD8171AC6D371C4FAF61.

The links and hashes identify the applied implementation and controls described above. The original pre-repair bytes and a separately recoverable diff are Unknown.
