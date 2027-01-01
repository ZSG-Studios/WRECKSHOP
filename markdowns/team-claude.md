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
messaging requires explicit user authorization for the current task. The first
entry of the local queue records what MAIN was granted.

## Session setup

1. Read the first entry of `.data/team/Queue.md`: phase, reserved write paths,
   releases and decisions. Older stop banners and releases are history.
2. Confirm the role, the Git root, `main` and HEAD. Say which tools the session
   lacks.
3. Keep your record at `.data/team/Execution/S1/Claude/<role>.md`.
4. Edit only your reserved paths. Ask MAIN before touching another file.

## Role mapping

The shared procedure and older records name narrower roles. Claude Code covers
them as follows. Do not create a session for a missing name.

| Named role | Claude lead |
| --- | --- |
| Daybreak leads and helpers, session startup, worker recovery, evidence integration | Daybreak |
| Startup & Selection | Client |
| Workflow tooling, validation and coordination chats | Warden |
| Test Infrastructure, Engine Suites, Performance, Evidence, Release QA | Testing & Validation |
| Toolchains, Packaging, Dependencies, Reproducibility | Tooling & Builds |
| Wasm Host, Wasm Worker, Native Guests, SDK | Addons & Experiences |
| World & Physics | Engine |
| Assets & Shaders, Foundry | Rendering & UI |

Where one lead would both write and independently review a change, MAIN names a
second reviewer.

## Completion events

This team has no Watchdog session, timers or persistent goals. MAIN reconciles
when a session reports completion or failure, and on changed inputs or releases.
Do not poll. End each assignment with a report MAIN can act on.

## Console programs

Start no console program from Git Bash. Read-only `git` and text tools are the
exception. Tooling & Builds is proving one hidden launch route, a helper run from
the app's Terminal panel; its record in the local team folder names the helper
and the evidence. Use it only once MAIN accepts that proof.
