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

The legacy groups remain available. `test grants` requests the three grant targets in the order shown above. `test messages` requests the two message targets in the order shown above. Cargo determines execution order. The aggregate runs all 27 integration tests.

```powershell
& $xmake ws -P $source --offline test grants
& $xmake ws -P $source --offline test messages
& $xmake ws -P $source --offline test
```

Verify the split on Windows x64 with a fresh isolated bridge run. Expect one passing test per individual invocation, three for `grants`, two for `messages`, and 27 for the aggregate. These synthetic checks cover the private bridge and its test dispatch. Product validation and live evidence follow the existing release process.

## Associate reviewed verification

Submit one exact selector with `ready ISSUE TOKEN suite/case "summary"`. An optional separate argument records a build prerequisite. A literal plus joins distinct case selectors in one ordered argument, up to 4,096 bytes total.

For WS-110, use `ready WS-110 TOKEN "native-rust-client-inline/contact-denial-decoded-originals-select-typed-presenters+layout/rust-test-inventory" "verify typed ContactDenial selection and its registration"`. Use the literal `+` list only as one quoted bridge argument. The bridge binds the exact request order to `ready` and the grant for WS-110 and WS-216.

Use `plan` to review work grouped by selector. After review, `link ISSUE TOKEN RELEASE-ID` drafts an association for the project queue. `take ISSUE TOKEN QUEUE RELEASE-ID` requires the exact current row, including selector order.

Submit a retained ordinary result with `pass ISSUE TOKEN RELEASE-ID RESULT_PATH`. Preserve independent review and any separately required live evidence.

For a bundle, use one ordinary `test-batch` with comma-separated CLI tokens. Actual batch order may differ from request order, and a named whole suite can cover multiple requested case IDs. The receipt must match a passing leaf for every requested suite/case and account for all changed input pins across those matched rows. The bridge returns the proof indices in request order. Keep independent review and signoff of the exact invocation. WS-110 also requires live presenter evidence from the original A and B clients after teardown.
