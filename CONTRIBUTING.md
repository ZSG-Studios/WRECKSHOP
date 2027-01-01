# Contributing to WRECKSHOP

Bug reports, fixes and ideas are welcome. Check the
[issue register](markdowns/issues.md) before proposing a large change or reporting
a bug. Use the existing issue folder for matching work. For a new issue, follow
the [issue-record procedure](markdowns/team.md#issue-records) so the assigned
owner can create the canonical record and align the work with the
[plan](markdowns/plan/README.md).

## Prepare a change

Follow [AGENTS.md](AGENTS.md) and the [Windows x64 setup](README.md#windows-x64).
Check the selected checkout and pinned tools. Keep each pull request to
one change. For tooling, expose commands through [`xmake ws`](xmake.lua).
Use [shared Lua orchestration](tools/pipeline/core/), JSON inputs and native
Rust helpers. Keep OS-specific work in the [host backends](tools/pipeline/backends/)
and Blender automation in Blender Python. When replacing PowerShell or PSD1,
preserve input checks, failure cases and evidence. Verify the replacement
through the workspace command before retiring the old path. See the
[portable pipeline contract](markdowns/skills/tooling.md#portable-pipeline).

## Choose and report checks

Use `xmake ws test-list` to find the exact selector and source file.
For example, [this discovery case](tools/tests/suites/discovery/cases/duplicate-qualification-row.lua)
introduces a duplicate row and expects the reader to reject it. The
[suite manifest](tools/tests/suites/discovery/suite.json) associates the
case ID with that file. Follow the [test authoring guide](markdowns/testing.md)
when adding or changing a case.

Check the [repair batch rule](markdowns/team.md#repair-batch-rule) before
starting any test. With the required inputs and release, select the scope
that matches your change.

```text
xmake ws --offline test-case discovery/duplicate-qualification-row
xmake ws --offline test-suite discovery
xmake ws --offline test-batch layout,discovery
```

These are alternative scopes. A focused case leaves full-suite obligations
open. The separate `xmake ws --offline test` command covers the locked
workspace and catalog. See [registered suites](tools/tests/suites/README.md)
for prerequisites, case inputs and evidence.

Include the revision, host and target, exact command, expected behavior
and observed result. For registered tests, check the final `result.json`
in the printed verification directory. Identify failures, skipped work and
anything reviewed only in source. Keep local paths and private logs out of
the pull request. Windows x64 verification comes first. Linux x64 and Apple
silicon macOS require their own results when qualification resumes.

**License of contributions.** Unless you say otherwise in the pull request, you
license your contribution under MIT or Apache 2.0, at the recipient's option.
That includes changes to `game/` and `editor/`, which Zachary David Rose
then distributes under [PolyForm Shield 1.0.0](LICENSES/PolyForm-Shield-1.0.0.md).
Submit only work you have the right to license, and name any third-party source
and its license.

Report security problems privately through [SECURITY.md](SECURITY.md).
