# CORE-00 — Guest-free startup and exit

**Stage 0 · CORE-00 passed on Windows LLVM at the tested revision.**
[CORE-00](../acceptance.md#wreckshop-checks) requires a windowless start of
`experiences/blank/` with mode `none`, no addons and Sandbox absent. The session
must enter and leave once, with no guest or package callback, no replacement
experience or profile, no surviving process or job, and a working catalog.

## Reviewed historical evidence

| Revision and target | Startup run (UTC) | Selected | Executed | Passed | Failed | Skipped |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| `eaea541fbe28c9eb908e86fceec6ee2c6d10698b`, Windows GNU | `2026-12-28_00-16-24-s08b-record` | 40 | 40 | 40 | 0 | 0 |
| `d9f7069774971f82589f9abbb5c1e94d29cd5a99`, Windows LLVM default | `2026-12-28_04-38-53` | 40 | 40 | 40 | 0 | 0 |

An independent reviewer checked the GNU startup execution and observed the
nine expected stdout lines, exit 0 and empty stderr in a separate run. The
unknown-experience control exited 1. The GNU workspace ran 32 tests, with
zero ignored and zero failed. Five separate faults failed their intended
tests, covering the IO pool, session spawn, task-count reads, cancellation
lifetime and thread-executor counting. The six worker tests in each fault
run were unexecuted because Cargo stopped at the failed host binary.

The earlier LLVM attempt at `99df447a` exited 1 after 40 passing child rows
and published no terminal startup receipt. After a launcher variable rename,
the startup execution role recorded a clean, default
`x86_64-pc-windows-gnullvm` run. The independent startup reviewer matched all
40 names in both logs, verified the 12 input identities and matched the
startup host to the subsequent 110/110 target receipt
`2026-12-28_04-40-33`. This review covers the recorded startup and refreshed
target. It establishes no final-revision F1 or F3 result.

| LLVM historical identity | SHA-256 |
| --- | --- |
| Startup receipt | `6643AF1FCF426DC5C901279D00148A47DA2031B4F79DBD7421DC544864690F86` |
| Refreshed target receipt | `0D98A14BE0238A1775947AE102C704359E03C97C69599472D32268AB07452E68` |
| Common startup host | `683D1ED0C288C330121AEDBAC9C1A9AACB72BD88120AFB46AD19DB2A713CA29F` |

## Frozen final expectations

Test input revision `16579e2249925fcfe8a403123b8dcb2e58040e49`.
The independently reviewed case sheet has SHA-256
`06AA22A0B9A54E2D488592CCA1ED142EF42A9937FFD6F26771AC614D826CC10C`.
The startup harness must observe exit 0 within 60 seconds, empty stderr
and exactly these nine stdout lines.

```text
loaded blank
mode none
client none
server none
session entered
session left
remaining 0
tasks unfinished 0
tasks tied to one thread 0
```

The task counts cover Bevy executors, including thread-tied tasks. Use the
separate process-tree and guest-runtime observations for descendants and
guest absence. Jobs outside Bevy executors are outside these task counts.

| Startup group | Exact ordered cases |
| --- | --- |
| 16 pass cases | `blank`, `catalog-list`, `catalog-movement`, `catalog-movement-rust`, `catalog-movement-c`, `catalog-movement-cpp`, `catalog-movement-zig`, `catalog-movement-odin`, `catalog-movement-c3`, `catalog-movement-assemblyscript`, `catalog-movement-csharp`, `catalog-movement-luau`, `catalog-elsewhere`, `catalog-blank`, `no-guest-runtime`, `manifest-at-limit` |
| 19 expected refusals | `unknown-experience`, `unknown-mode`, `empty-mode`, `missing-mode`, `mode-mismatch`, `absent-addon`, `undeclared-addon`, `unused-addon`, `wrong-realm`, `missing-profile`, `reserved-id`, `duplicate-id`, `guest-required`, `missing-argument`, `unknown-argument`, `catalog-unknown`, `catalog-blank-elsewhere`, `manifest-oversized`, `linked-package` |
| Five controls | `fallback-movement`, `leftover-process`, `leftover-grandchild`, `guest-runtime`, `catalog-changed` |

## Observations on local main

**F1 — Session lifecycle.** At `c5899dbaedadee5725ff674e33ebb7b0b9a63b8c`,
the scoped fault run selected all 26 host tests. The clean run passed 26/26.
Removing the session spawn in the test fixture gave 25 passes and the sole
expected failure,
`runtime::startup::tests::one_session_exists_while_open_and_none_after`,
which observed zero sessions while Open, expected one. The completion
record SHA-256 was
`7E20336746DEBE28E97594156A88A48EE8DD2878BDF23B7103CCCF4CC6CF8003`.
The subsequent clean workspace test at that exact revision,
`2026-12-28_08-40-35-main-verified`, passed all 152 frozen names across
six binaries with zero failed, ignored or filtered. Its receipt SHA-256 is
`173DB95B3FD9B704364EF64C5F95FB4DF5FC7AD4E8BCDD1B6F80927CB559D484`.

**F2 — Windowless startup.** At
`500460510a4aa31cfe638d52a4787134cc4f9d1d`, the attempt
`2026-12-28_08-56-49-z-cache` recorded 39/40 and exit 1. The blank
launch matched all nine lines. The sole failure, `catalog-elsewhere`,
stopped before launching because the harness selected a working directory
inside the workspace. The correction validates an existing external
working directory for that child and keeps tools, temporary writes and
outputs within the selected workspace data root.

At `426640b603ecb8b525235901eb4770e70b9e3bfc`, the build tooling and
startup validation roles separately recorded the following headless runs.
Both matched all 40 frozen names once, including all 19 refusals and five
controls. Both observed the exact nine-line blank stdout and ten ordered
external-working-directory catalog lines, final newline included, with
empty stderr and exit 0 in both positive children.

| Setup context | Startup receipt (UTC) | Selected / executed / passed | Failed / skipped | Receipt SHA-256 |
| --- | --- | --- | --- | --- |
| Empty-root setup lineage | `2026-12-28_09-57-48-z-empty-play` | 40 / 40 / 40 | 0 / 0 | `836A7D8BEC8FA0EEA27045D42E6683FE43E2A5DDC347ED6C4D86A45AB32A5040` |
| Cache-only setup lineage | `2026-12-28_09-58-14-z-cache-fixed` | 40 / 40 / 40 | 0 / 0 | `ACB52248491286EEB77C883B6D1AAFEFA6E2C82DF75EB8EA81F6FD89B9BFB257` |

Both runs retained their own executable identity. The empty-root lineage
host SHA-256 was
`A6F085E8DACF430DAA9CB43C578D7E72F7A09C5643BCE5DEFC90CBB16C8F93EB`.
The cache-only lineage host SHA-256 was
`9B2A77ADAE27C2601B7AFBAB63ABF4C8301415EB818E489A0A06D9189EF2A54A`.
The latter receipt binds the corrected harness SHA-256
`25CE0893013BA7B89A19C77F44602F789E3B03243BAEECEE60E7CD4F923916CA`.
Outer recorder times include overhead and concurrent work.

**F3 — Standalone catalog.** At `500460510a4aa31cfe638d52a4787134cc4f9d1d`,
the default offline list exited 0 with `movement`, `movement-assemblyscript`,
`movement-c`, `movement-c3`, `movement-cpp`, `movement-csharp`,
`movement-luau`, `movement-odin`, `movement-rust` and `movement-zig`
in order. Describing movement exited 0 with
`experience movement 0.1.0 | mode movement | client and server: movement-rust`.
Describing `movement-unknown` exited 1 with
`unknown builtin: movement-unknown` and no fallback lines. The paired
program identities were unchanged during those commands.

Testing subsequently verified 7/7 built consumer checks, including the
grouped startup catalog and worker checks, and 71/71 light controls at
`426640b603ecb8b525235901eb4770e70b9e3bfc`. These support the primary
consumer path. The F2 receipts above belong to the two selected data
roots and the standalone F3 observations retain their own revision.

## Final Windows LLVM evidence

**CORE-00 passed on `00d6965973e778cb08a6d18c05eb1a3ad56b3054`.** Testing
ran the default host checks on clean local main with
`x86_64-pc-windows-gnullvm`. The independent reviewer matched the recorded
case names and counts. This SHA identifies the tested source. Record the
later documentation commit separately.

| Check | UTC receipt run | Observed result | Receipt SHA-256 |
| --- | --- | --- | --- |
| Workspace build | `2026-12-28_11-37-42-final-base` | Exit 0, default features | `427761DDB617161CFCFE241E46107D2D7752279F40CDE350D988843FEED9FFD4` |
| Workspace tests | `2026-12-28_11-38-24-final-base` | 152 selected, executed and passed across six binaries, with zero failed, ignored or filtered. Internal catalog comparison matched ten rows. | `4CCB940F5BD0B243159F9C76E746ABE7618DE845172541F9AE571243AE856005` |
| World, separate supporting check | `2026-12-28_11-39-35-final-world` | 35/35 including the receipt-only `0A-N5`; 34 names also appeared in the log. | `BA3DAE587FF0AB7F001B267E1FDBEBF7AED13F0497A66D32F5542ED4AFCD8E97` |
| Blank startup | `2026-12-28_11-40-31-final-startup` | Exit 0, 40 selected, executed and passed, with zero failed or skipped. Every exact frozen name appeared once. | `A3F74E15D751F4C752FEFC029C0BDA9C56190A96C7D0F58ECEC6E0BCCBB48513` |

The clean workspace suite includes the session lifecycle test. Its product
source and fault inputs are unchanged from the recorded session-spawn
control at `c5899dba`, which failed only the named zero-sessions assertion.
That control remains attributed to its execution revision.

Blank startup selected no addon or mode. It matched the nine-line output
above, including zero unfinished and zero thread-tied Bevy tasks. The
harness found no surviving process. Its external-working-directory catalog
matched the ten ordered entries. The three standalone catalog commands
returned 0, 0 and 1 respectively and matched the ordered list, exact movement
description and expected unknown-builtin refusal without fallback. The
program identities stayed stable during those three commands.

The startup receipt identifies host SHA-256
`BFF7658FDCEBD107E3F15C745131E8C44ECE723594E7DAF70AA840A63DA619B6`,
which matches the post-test workspace host. The preceding workspace build
recorded host SHA-256
`CCF34C28048EB82CDCE422C83FF88ED37239496D6F58DB38C309CEA9C4FA893C`.
The worker identity recorded in both was
`7D6B553D1DF034F264FEC3D015D678C17846BAF5186341D474D932FA5CAEF793`.
These hashes establish the startup and workspace observations. Final
package-pair qualification is separate.

The durable result and post-record Z5 inventory remain separate from this
execution verdict. Graphical startup and live guest gameplay are outside
CORE-00.
