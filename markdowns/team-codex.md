# WRECKSHOP team in Codex

Follow the shared [team procedure](team.md). This covers Codex chats only.
Claude Code sessions use [their own guide](team-claude.md).

Use the existing WRECKSHOP project chats. Verify project ID, thread ID, role,
current model, working directory and actual Git root before dispatch. Check
the latest turn for an existing job, pause or hold. Use Astra 6.3 selectively
for complex roles and Sol 6.2 otherwise. Preserve Daybreak. For requested model
changes edit the existing chat directly. Never recreate or archive it to switch
models. Do not substitute EGP workers or spawn extra agents.

## Running one stage

When the user requests stage goals, MAIN and Warden follow the
[stage boundaries](team.md#stage-boundaries) and
[live checks](team.md#continuous-loop-when-requested). Each checks its own
goal in its own chat. MAIN owns acceptance. Warden observes actual turns
and records missed pickups, stalled jobs and completed work. Keep the
active roster, exact worktree overrides and handoffs in the local records.
Keep the other app stopped during a takeover.

Use the returned turn ID and evidence of work to confirm pickup. Read
replies and shared records directly. Use one sender for each authorized
assignment. If delivery fails, report the gap and keep independent work
moving. Never schedule a substitute for a paused chat.

At the user's requested stage boundary, Warden records the last check,
releases its reservations and pauses its goal. MAIN verifies the handoff,
reports any remaining scope and pauses its own goal. On explicit resume,
check current goals and branch tips before reactivating the loop.
