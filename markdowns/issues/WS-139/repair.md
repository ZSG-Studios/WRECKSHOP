# Repair

[Overview](README.md)

WW18 installed the narrow WW17 correction. It excludes only the independently joined exited fault at the exact sequence, worker incarnation and request. WH25 independently reviewed that predicate and rehashed all five installed postimages: 957437A9, AAE69FD8, FBF92405, C2408BA2 and B3D3CC0A.

## Dated record

2026-12-29. Focused source release at 10:19:15.895 UTC, 483.521 seconds from the finding. Warden closed the installed reader scope at 10:21:25 UTC.

## Source changes

Historical applied reader `tools/live/trace.ps1` moved from 0C1C3710 to 957437A9, narrow reviewed patch 3FEF7E2C. Historical checksum-only updates kept dependent readers on the repaired source: `tools/live/gameplay/trace-readback/reader.ps1` 2969A80F to AAE69FD8, `tools/live/gameplay/paired-comparison/compare.ps1` E47C7942 to FBF92405, `tools/live/gameplay/paired-verdict/tuple.ps1` ACE5FBFD to C2408BA2 and `tools/live/gameplay/readers.ps1` C786D5CA to B3D3CC0A. The reader change excludes only the independently verified exited-fault tuple.
