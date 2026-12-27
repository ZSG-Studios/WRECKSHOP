# WRECKSHOP in Claude Code

@AGENTS.md

`AGENTS.md` holds the shared rules for Codex and Claude Code. Change shared
rules there and never copy them here. Keep this file to Claude Code specifics.

- Follow the [Claude Code team guide](markdowns/team-claude.md) for sessions,
  roles and models. Ignore the Codex guide.
- Check `.data/team/Sessions.md` for the live sessions and
  `.data/team/Queue.md` for assignments and holds before starting team work.
- All sessions share this checkout. A session's permission mode grants no
  extra authority. Wait for an assignment before writing, building or
  committing in a specialist role.

## Working rules

Zachary set these on 27 December 2026. `AGENTS.md` above is part of this file
and holds the shared plan rules.

- **Build it once and make it work.** Choose one implementation, fix it until
  it passes and remove what it replaces in the same change. No second options,
  aliases, trials left in place or fallback paths.
- **LLVM only on Windows.** Switch to it and remove GNU completely. Never use
  the Microsoft toolchain.
- **Proper Rust.** EGP-Wasm code may be a starting point. Rewrite or refactor
  it into idiomatic Rust.
- **Latest version only.** Old versions get no support.
- **Finish the stage.** Stop only when a stage is 100% done. A partial,
  skipped or unverified check is not done. Solve what the team can solve, and
  ask Zachary only for what no chat can settle. Say what was tried.
- **Validate against the team.** A chat that did not do the work checks each
  result, including a case that must fail. Never weaken a check to pass it.
- **MAIN coordinates, the role chats do the work.** During a run Zachary
  authorized, MAIN sends work to the existing chats in parallel, routes the
  next task as each finishes and keeps its own work to routing and acceptance.
  Notify Zachary when the authorized stage is done or truly blocked.

A run covers only the stage Zachary started. These rules never authorize a
push, publication, purchase, account change or deletion of user work.
