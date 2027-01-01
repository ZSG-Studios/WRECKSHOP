# WRECKSHOP MAIN bridge

The bridge associates repair claims with reviewed verification in one checkout. The project queue and its release process govern execution.

## Build and isolated checks

The commands below are for Windows x64. From the repository root, use the approved Xmake executable and offline toolchain.

Linux x64 and Apple silicon macOS execution is deferred pending host qualification. See the [portable tooling guide](../../../markdowns/skills/tooling.md#portable-pipeline) for the reviewed linker path, matching SHA-256, and macOS SDK prerequisites.

```text
xmake ws -P tools/workflow/main --offline build
xmake ws -P tools/workflow/main --offline test
xmake ws -P tools/workflow/main --offline test selector_set
```

The optional test argument names an integration target. The tests use synthetic local fixtures.

Set the approved Xmake executable and the repository-relative source directory for the Windows examples.

```powershell
$xmake = '<approved Xmake executable>'
$source = 'tools/workflow/main'
```

Each filename selector runs one Rust integration test. From the Windows checkout root, use the same `$xmake` and `$source` paths as above.

```powershell
& $xmake ws -P $source --offline test grant_current
& $xmake ws -P $source --offline test grant_ambiguous
& $xmake ws -P $source --offline test grant_identity
& $xmake ws -P $source --offline test message_ack
& $xmake ws -P $source --offline test message_transfer
```

The legacy groups remain available. `test grants` requests the three grant targets in the order shown above. `test messages` requests the two message targets in the order shown above. Cargo determines execution order. With no selector, Xmake passes Cargo `--tests` and discovers the integration targets present in the tool workspace.

```powershell
& $xmake ws -P $source --offline test grants
& $xmake ws -P $source --offline test messages
& $xmake ws -P $source --offline test
```

Verify the split on Windows x64 with a fresh isolated bridge run. The selected target can contain multiple test cases. Check the aggregate receipt against the targets actually discovered, including the issue-folder, checkout and repair controls. These synthetic checks cover the private bridge and its test dispatch. Product validation and live evidence follow the existing release process.

Use the aggregate `test` command for the full isolated bridge suite. It discovers targets instead of using a fixed count. For focused issue workflow checks, select `issue_pages`, `issue_context`, `issue_desk`, `issue_repair`, `issue_execution` or `issue_archive` using the same offline `test <target>` form. Retain the scope and result of each invocation under its own release.

## Issue records

Use the exact issue ID from the [issue register](../../../markdowns/issues.md). The register links to each issue's canonical folder at `markdowns/issues/WS-###/`. Keep the current finding, state, owner and verification summary in that folder's `README.md`, with detailed repair, review and verification records alongside it.

Use an existing issue ID and its exact reviewed selector when associating evidence below. Keep issue facts and history in the issue folder. Queue releases, bridge receipts and raw verification outputs retain their operational roles. When a binding points only to an off-tracker record, correct the issue reference before associating its proof.

### Start from a clean checkout as Codex

Use the existing primary checkout of the public WRECKSHOP sources. Read its agent guide, find the assigned open issue in the register, and read the canonical overview and relevant phase file. The issue records are versioned. Prior `.data` state, a saved roster, chat memory, and access to another chat are unnecessary for these two commands.

Use the approved Windows x64 executable from the offline workflow build above. If it is missing, use that existing in-place build route under the applicable release. Take the executable path and full SHA-256 from the approved build receipt and confirm they match the file before invocation. From the checkout root, set `$main` to that executable path, `$checkout` to the checkout's absolute path, and `$id` to the actual assigned issue. Set `$phase` to exactly one of `repair`, `review`, or `verification`.

```powershell
& $main --root $checkout codex issue-start $id $phase
```

Use the returned canonical phase path and baseline. In the same turn, record the phase's substantive work in that file. For repair, identify the changed paths, behavior and remaining checks. For review, record the exact inputs reviewed, findings and disposition within the assigned review scope. For verification, record the exact checked inputs and original evidence, its outcome, and any outstanding proof. If execution is held, record the missing evidence and trigger without claiming a result. Have the overview's writer keep its status and next step current.

Set `$baseline` to the exact returned baseline and finish the same issue and phase.

```powershell
& $main --root $checkout codex issue-finish $id $phase $baseline
```

Completion checks the matching phase record and returns the current revision and pointer. An unchanged file, a change only to another issue or phase, or a malformed record cannot complete the phase. These commands carry no execution or closure authority. Use the paired desk below only when a real pairing already exists and the assignment requires it. Warden reconciles the derived register and any applicable archive from canonical records under the reviewed publication procedure below.

### Daily issue archives

The canonical issue folders remain readable after closure and after archive admission. The archive records the four reviewed public Markdown files as they stood at admission.

- A closed overview has standalone `**Closed UTC** YYYY-MM-DD` and `**Archive UTC** YYYY-MM-DD` lines immediately after `**Owner**`, in that order. Use the verified UTC date of closure in both fields. If that historical date cannot be proved, use `**Closed UTC** Unknown` and the actual UTC date of first archive admission for `**Archive UTC**`.
- An open overview has `**Next**` directly after `**Owner**`. It has no current closure or archive date. On reopen, retain the recorded closure in History and preserve the prior archive date in `**Earlier archives** YYYY-MM-DD`. For multiple earlier dates, use a comma and a space between dates. Place this optional field after `**Next**` when open and after `**Archive UTC**` when closed. Preserve the historical snapshots when the issue closes again.
- Each daily file is `markdowns/issues/archive/YYYY-MM-DD.zip`. It contains exactly `WS-###/README.md`, `WS-###/repair.md`, `WS-###/review.md` and `WS-###/verification.md` for each included issue, with byte-identical public text. Keep public script references and safe change excerpts in `repair.md`. Keep raw evidence, original authorizations, binaries, caches and private material in their existing custody.
- Archive admission uses the canonical issue folders and explicit dates. The derived index is a reader, so its current contents do not drive archive membership. Only closed issues contribute current files. Preserve all previous entries when the current UTC day's archive accumulates, and use the same entries on an unchanged repeat. A finished UTC day's existing archive is immutable.

Use the approved Xmake executable from the primary checkout. The offline bridge build prints the executable path and SHA-256. The Windows x64 task resolves `.data/build/workflow/main/x86_64-pc-windows-gnullvm/debug/wreckshop-main.exe`, verifies the supplied `--cli-sha256` against that executable, then invokes it with the primary checkout root and the `codex` command. The issue command uses the existing executable without building it. Build and test options stay with the separate build and test routes above.

Use the reviewed Xmake task and the matching approved binary. Set `$cliSha` to the full reviewed executable SHA-256, then use the four public verbs through the same offline entry point.

```powershell
& $xmake ws -P tools/workflow/main --offline "--cli-sha256=$cliSha" codex archive-issues
& $xmake ws -P tools/workflow/main --offline "--cli-sha256=$cliSha" codex generate-issue-index
& $xmake ws -P tools/workflow/main --offline "--cli-sha256=$cliSha" codex check-issues
& $xmake ws -P tools/workflow/main --offline "--cli-sha256=$cliSha" codex check-issue-archives
```

- `archive-issues` publishes eligible snapshots from the canonical folders and reports the UTC day and archives written. Unchanged repeats leave existing snapshots unchanged.
- `check-issue-archives` checks archive membership, retained dates and byte identity for current snapshots without writing.
- `generate-issue-index` writes the complete derived Markdown index to stdout. It includes links to actual daily archives, with the active UTC day labelled `YYYY-MM-DD UTC (provisional through YYYY-MM-DD UTC)` using the same date in both positions. Finished-day links use `YYYY-MM-DD UTC`.
- `check-issues` validates canonical folders and the saved index against the derived result.

Xmake inherits the bridge's streams and propagates a nonzero child exit. Capture generator stdout byte-for-byte in a fresh temporary file, with stderr separate. Avoid text conversion or an extra newline. The generator does not write the register. After zero exit and review of the exact generated bytes, the register owner may replace the saved index under the existing writer release. On failure, preserve the original index and retain the capture and diagnostics.

For catch-up, use explicit closure and archive dates from the canonical folders. The writer can create a missing ZIP for a finished day with verified historical closures. An existing finished-day ZIP stays immutable. Missing or differing members in it require a MAIN decision on the exact day, issue and member. Preserve its recorded date and bytes. A first admission with `**Closed UTC** Unknown` must use the actual current UTC day. The current day's ZIP can gain new closed snapshots while retaining all existing member bytes.

If the UTC day changes during archive preparation, publication refuses to continue on the stale day. Keep any earlier day writes already completed, recheck actual archives and metadata, then resume only under the applicable release. After the archive writer hands back custody, review and save the generated index, then run the issue and archive checks.

## Advisory issue reconciliation

Use [Short wakes](../../../markdowns/plan/delivery.md#short-wakes) to resume the recorded assignment. Refer to the existing assignment and evidence pointers when reconciling changes to the working set.

On the approved built MAIN executable, run `wreckshop-main --root CHECKOUT codex watch-issues` with one UTF-8 JSON request on stdin, followed by EOF. The request is at most 64 KiB and the command takes no positional arguments. Use the request types defined in [watchdog.rs](src/watchdog.rs) for the schema and refer to original evidence already checked by the calling workflow. The four-operation Xmake issue route above remains separate.

Read the single JSON response for the current revision, closure, index/archive sync flags and advisory delta. A stale identity or conflicting event needs review. Use the relevant existing release and confirmed destination pickup before applying any transfer. The command itself only reads and advises. It starts no work, changes no working set, and grants no authority.

## Associate reviewed verification

Resolve the current issue revision with `issues ISSUE`. Check out the reviewed source paths with `checkout ISSUE REVISION PATH...`. The checkout records ownership intent. The queue and its release rules govern execution.

The checkout owner records the repair in the issue folder and submits its exact canonical pointer. An optional separate argument is the prerequisite build receipt UUID or full SHA-256. Use one exact `suite/case` selector, or join distinct selectors with `+` in one quoted argument in request order, up to 4,096 bytes.

```text
ready WS-651 TOKEN suite/case markdowns/issues/WS-651/repair.md
ready WS-651 TOKEN "suite/first+suite/second" markdowns/issues/WS-651/repair.md BUILD-RECEIPT-ID
```

Use `plan` to review ready work grouped by selector. `link ISSUE TOKEN RELEASE-ID` drafts a queue association that binds the issue, checkout token, ordered selectors, repair binding and handoff request. Once MAIN releases the exact association, `take ISSUE TOKEN QUEUE-REVISION RELEASE-ID` checks the current queue, current issue folder revision and unchanged reviewed source inputs. If the issue folder changes before pickup, review it again, refresh with `refresh ISSUE TOKEN REVISION` and resubmit `ready` for a fresh release. Finish an active verification before refreshing a changed folder.

Submit a retained ordinary result with `pass ISSUE TOKEN RELEASE-ID RESULT_PATH`. For a failed check, use `fail ISSUE TOKEN RELEASE-ID markdowns/issues/ISSUE/verification.md [RECEIPT-ID]` with the real issue ID substituted in the path. The checkout owner uses the canonical `review.md` pointer when releasing the checkout after review. Keep the independent checkoff and any required live proof in the issue folder.

For a retained receipt that requires issue re-review, preserve the original. When the checkout owner needs to relinquish without verification credit, review the changed folder, obtain its current revision with `issues ISSUE`, and refresh the checkout with `refresh ISSUE TOKEN CURRENT_REVISION`. Then use `release ISSUE TOKEN markdowns/issues/ISSUE/review.md CURRENT_REVISION`, substituting the actual issue ID in the path. This form requires a stale receipt and the exact refreshed revision. It returns `relinquished_without_verification_credit` and the retained original receipt. The ordinary release form omits the revision and refuses a stale receipt.

For a bundle, use one ordinary `test-batch` with comma-separated CLI tokens. Actual batch order may differ from request order, and a named whole suite can cover multiple requested case IDs. The receipt must match a passing leaf for every requested suite/case and account for all changed input pins across those matched rows. The bridge returns proof indices in request order. WS-110 also requires live presenter evidence from the original A and B clients after teardown.
