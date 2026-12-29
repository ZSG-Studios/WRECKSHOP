# Contributing to WRECKSHOP

Bug reports, fixes and ideas are welcome. Open an issue before a large change so
the work fits the [plan](markdowns/plan/README.md).

1. Follow [AGENTS.md](AGENTS.md) and the [Windows x64 setup](README.md#windows-x64).
   Check the selected checkout and pinned tools before use.
2. Keep each pull request to one change. For new tooling follow the
   [tooling guide](markdowns/skills/tooling.md). Expose the command through
   `xmake ws`. Share Lua coordination, JSON data and native Rust helpers.
   Keep OS-specific work in separate Windows, Linux and macOS backends.
   Use Blender Python for Blender automation.
3. Follow the [test authoring guide](markdowns/testing.md) to register the
   exact suite, case and source file. When replacing PowerShell or PSD1,
   preserve the original input checks, failure cases and evidence. Verify
   the replacement through the workspace command before retiring the old path.
4. Report what ran, the target and the result. Name anything still untested.
   Verify Windows x64 first. Linux and Apple silicon macOS require their own
   results when qualification resumes.

**License of contributions.** Unless you say otherwise in the pull request, you
license your contribution under MIT or Apache 2.0, at the recipient's option.
That includes changes to `game/` and `editor/`, which Zachary David Rose
then distributes under [PolyForm Shield 1.0.0](LICENSES/PolyForm-Shield-1.0.0.md).
Submit only work you have the right to license, and name any third-party source
and its license.

Report security problems privately through [SECURITY.md](SECURITY.md).
