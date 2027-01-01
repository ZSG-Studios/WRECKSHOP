# Repair

[Overview](README.md)

On 2026-12-29, Cargo's EN76 server build succeeded and rebuilt the reviewed worker. The comparison expected a server-only change and stopped before completing the planned sequence. EN77 stopped on a second ledger path. The repair binds both debug and published server and worker outputs to the build record and uses a single reviewed ledger for the client preflight.

## Source changes

The operative change was to the reviewed expected-output map and ledger selection used by the paired publication, rather than a change to the worker binary simply to satisfy the comparison. Public [tools/pipeline/domains/build/roles.lua](../../../tools/pipeline/domains/build/roles.lua) shows the role publisher at checkpoint `dca92ed003215a5b0d636b6ec38d0a2bb7827043`, blob `16eca287b05c12324349fb01a37635945e001f61`. It is a source reference for the publication mechanism, not the historical operator patch. The exact public before/after script revision for the map and ledger correction is unknown. The corrected behavior was used in the recorded ordinary paired publications.
