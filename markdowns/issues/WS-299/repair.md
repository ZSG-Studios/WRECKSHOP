# Repair

[Overview](README.md)

2027-01-01 · Start with the [scheduling role resolver](../../../tools/pipeline/domains/scheduling/roles.lua) and the [base-team contract](../../plan/delivery.md#base-team-and-specialist-chats). The baseline implementation reads the legacy directory and roster sections.


## 2027-01-01 — Integrated resolver

The old resolver used team-prefixed titles and had no project-wide specialist accounting. The new path requires the exact 16 base names in the Base directory schema and resolves those names under Codex threads. Voice and Watchdog count for thread conflicts and are excluded from assignment routing.

The resolver counts reservations across owners. Only active specialists with a real, unique thread can route. Reserved, starting, paused and retiring rows still consume capacity. Before a thread exists, a reserved or starting row can use a backticked dash. A restored thread reuses its reservation row. Repeating a key or thread makes the specialist pool invalid, as do malformed rows and a count above 16. Unaffected base owners remain available. Specialist queue keys are the full title suffix following the project prefix.

The original role map remains the first return value. The optional second value reports occupied, limit, available and valid. The current intake consumes the role map. When an owner cannot resolve, the existing recovery path holds the prior writer claim. The historical parser remains available for legacy rosters without the modern specialist section. MAIN must migrate the modern directory and local roster together before use.

- [Source](../../../tools/pipeline/domains/scheduling/roles.lua)
- Before SHA-256 `0F15986811978A1C76987211B59ABD3B9DF1CDA0204321226BE655D503213109`
- Installed SHA-256 `BAF75CDA4FCDFC16FC119A27B991F18659D6347DDC809AF5935EE4B1B03F99FE`

Source readback confirmed the existing intake and recovery paths. Independent review, fixture execution and live roster migration remain pending.

2027-01-01 — MAIN corrected the table parser in roles.lua (88E1273C) to check all four separator cells and the state and owner header. The roster case (4BA3574F) checks pool totals, pending slots, same-ID restoration, capacity and individual invalid rows alongside a routable specialist. The bounded recovery extension in handoff.lua (5AB6FF67) and intake.lua (98641372) adds a passive decision to reviewed turns. The caller supplies the existing handoff history. The dispatch-recovery case (44018A20) separates missing, blocked, duplicate, pending and verified outcomes. No automatic sender or timer was added. Independent recheck and runtime proof remain due.
