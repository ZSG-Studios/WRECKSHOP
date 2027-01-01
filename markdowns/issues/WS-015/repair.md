# Repair

[Overview](README.md)

## Recorded finding and cause

Diagnostic capture needed to yield correctly around an ordinary Movement write without overtaking ready Contact or claiming receipt before raw bytes were accepted.

## Recorded correction

The production caller consults the writer ledger and permits diagnostic yield only after ordinary Movement raw receipt and while Contact is unavailable. An available ordinary request wins first. Focused controls cover competing-ready Contact, before-raw/null/unarmed refusals and the positive yield. CL32 reviewed the actual application call site and matched UI22/23 builds to NET37.

## Record date

2027-01-01: Preserved from the issue overview without changing original evidence scope. Applicable historical dates and identities remain in the overview and verification record.

## Public change references

Historical targets: `game/client/rendering/frame_writer.rs` and `game/client/rendering/screenshot.rs`, covered by UI22 patch `5EA999021A18C0611FB759D5304BC63A36747FE0D2C61063D7134A7B07FE3B96`. Recorded frame-writer preimage `BF2F8BDD65CD691313C2AAB8CB92EF2FDBF8459797DE2BD30906541A4DC14DD8`; reviewed final frame-writer `0EBC5600FE8CF48DD870B24BBDD60367AF223E1374715D869101C855981E1C2D` and screenshot `23B20D74F4174C2A3CBFA9DDBBEAE96851557DEF47EC6ECCDFC0E9B38002A272`. Exact screenshot preimage: Unknown in this readback. Applied rationale: use accepted ordinary raw-byte status and preserve ready Contact precedence, rather than selecting diagnostics from queued intent. No historical patch file or executable duplicate is published here.
