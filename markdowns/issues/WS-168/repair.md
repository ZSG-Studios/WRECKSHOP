# Repair

[Overview](README.md)

The persisted reader rehashes both retained Cargo streams and the installed Cargo executable and requires the exact subject command and successful exit. The producer records the Cargo executable digest around invocation. The history writer and reader now share a subject inventory that includes workspace, client, server and development checks. The earlier unknown-subject refusal was before Cargo and cannot establish a native check result.

## Applied producer, reader and inventory

- [receipts.rs](../../../tools/pipeline/domains/build/consumers_native/src/receipts.rs) added the expected command, terminal and original stream checks in the first reviewed repair, from SHA-256 `AB82E165C6C555DB3B50138C492F89221CC075E1F64F7423332D9443E3A5A2A4` to `EE6F0CE75EE2616ADD532C7B4AAADDA0659DC673318D8A16A821F24B3DAE45CE`. The later executable-identity correction pairs this reader with [upstream.lua](../../../tools/pipeline/domains/build/upstream.lua), whose producer records and rechecks the Cargo executable digest. The full before/after digests for that follow-up pair are Unknown in the cited review.
- The applied admission correction added the four exact subjects in [inventory.json](../../../tools/tests/suites/build-consumers/inventory.json), postimage `09BCAC518068E8D619E5A9B01583F27CB2FA3AA6EE75D48778AF9821E93C9E83`. [history.rs](../../../tools/pipeline/domains/build/consumers_native/src/history.rs), postimage `998652FBDFF71457C4D988709FCEF82AF21171F98D4D98AB6EC7E9C2AB24583C`, exposes the existing shared admission predicate to the fixture. [history_cases.rs](../../../tools/pipeline/domains/build/consumers_native/src/history_cases.rs), postimage `E6B32FC0BE45FD31EEB793E336A743E7C2AE036D4236BA97D851DD61FC7D7298`, exercises the real claim and receipt path for all four subjects and keeps the wrong-command, altered-output, replaced-executable and nonzero-exit refusals.
