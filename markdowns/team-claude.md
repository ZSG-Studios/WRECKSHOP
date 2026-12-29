# WRECKSHOP team in Claude Code

Follow the shared [team procedure](team.md). This covers Claude Code sessions
only. Codex chats use [their own guide](team-codex.md).
Apply [coordinator-only execution](team.md#coordinator-only-execution) to
every swarm command, including setup and retries.

Use the existing sessions titled `WRECKSHOP · <role>`. Verify session ID, role,
current model, working directory and actual Git root before dispatch. Check
the latest turn for an existing job, pause or hold. Use Opus 5.6 for MAIN,
Voice, Engine, Shared, Networking and Addons & Experiences. Use Sonnet 5.6 for
the other roles. Preserve Daybreak. For requested model changes edit the
existing session directly. Never recreate or archive it to switch models.
Do not substitute EGP workers or create extra permanent sessions.

Apply [parallel assignment](team.md#parallel-assignment) at startup, on
recovery, with every message and at handoff. For large tasks with independent
parts, each parent must dispatch permitted subagents together. Respect
explicit permission requirements for the current task, pauses and Daybreak
boundaries. Record any exception in the owning handoff. Verify pickup from
actual work and consolidate results once without polling. Cross-session
messaging requires separate explicit authorization.
