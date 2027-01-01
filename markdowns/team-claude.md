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
entry of the local queue records what MAIN was granted. Use
[Short wakes](plan/delivery.md#short-wakes) for direct sessions and authorized
Warden, helper and non-issue dispatch. Keep scope and instructions in the
assigned file, including pickup prerequisites and the exact release for a
command. On resume, read changed material and recheck active holds.

## Session setup

1. Read the first entry of `.data/team/Queue.md`: phase, reserved write paths,
   releases and decisions. Older stop banners and releases are history.
2. Confirm the role, the Git root, `main` and HEAD. Record missing tools when
   they block the assignment.
3. Keep operational pickup, release and evidence pointers at
   `.data/team/Execution/S1/Claude/<role>.md`.
4. Edit only your reserved paths. Ask MAIN before touching another file.

## Issue records

Keep issue facts and history in the sole issue folder at
`markdowns/issues/WS-###/`. Its `README.md` is the current overview. Record
repair details in `repair.md`, review decisions in `review.md` and proof in
`verification.md`. Keep each document linked to the overview. For open
issues, keep the next decisive action and its trigger on the overview’s
standalone **Next** line.

Warden derives the [issue register](issues.md) from these folders. Keep
operational records to pickup, release and evidence pointers or hashes.
Preserve original receipts, grants and safety records in their existing
locations. Put issue findings, decisions, results and history in the issue
folder.

For a closed issue, put **Closed UTC** and **Archive UTC** immediately
after **Owner**. Use the verified closure date in `YYYY-MM-DD` for both.
When the historical closure date is unproved, use `Unknown` for **Closed UTC**
and the recorded initial archive admission date for **Archive UTC**. Open
overviews use **Next** and omit the current closure and archive fields.
When an issue reopens, retain known snapshot dates in **Earlier archives**
and preserve its dated history and archived bytes.

The derived register links to daily public snapshots at
`markdowns/issues/archive/YYYY-MM-DD.zip`. The active UTC day is provisional.
Finished days are immutable. Each snapshot keeps the four closed issue
documents byte-identical. Public script and patch excerpts belong in
`repair.md`. Keep the canonical issue folder readable after archiving.
This is a MAIN-authorized workflow operation. It adds no scheduled work
or authority to resume paused sessions.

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
Do not poll. Leave the result or blocker and evidence pointer in the assigned
record. MAIN verifies pickup and completion from actual work.

## Console programs

Start no console program from Git Bash. Read-only `git` and text tools are the
exception. Tooling & Builds is proving one hidden launch route, a helper run from
the app's Terminal panel; its record in the local team folder names the helper
and the evidence. Use it only once MAIN accepts that proof.
