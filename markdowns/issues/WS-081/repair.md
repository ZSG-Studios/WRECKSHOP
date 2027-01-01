# Repair

[Overview](README.md)

## Recorded finding and cause

RQ76 reproduced a client baseline reaching stdout before the Host writer flushed the matching B publication. Host journal lag was unmeasured. Duplicate or contradictory rows must still refuse.

## Recorded correction

TB55 owns the bounded readiness repair; RQ77 independently replays it. Server accepted the wave-1 correction by source review. The trial startup race was also identified. Current trial_startup.lua identity: 86AB3D908F4010C9109A51C0E457BA8A66450DAF7DF6E1C051F724D0CEF9E206. The Engine review BEC069AB named full-b-publication-readiness unit 2AD7AFDE. Matching latest combined-input reviewer: Unknown; do not transfer an earlier review across changed bytes.

## Record date

2027-01-01: Preserved from the issue overview without changing original evidence scope. Applicable historical dates and identities remain in the overview and verification record.

## Public change references

Applicable public targets: `tools/pipeline/domains/daybreak/trial_startup.lua`, `tools/pipeline/domains/daybreak/launch.lua` and `tools/pipeline/domains/gameplay/session/full_publication.lua`. The bounded repair waits for a not-yet-flushed matching admission/publication instead of immediately treating absence as contradiction; original deadline and duplicate/contradictory-row refusals remain. Current checked trial-startup identity is `86AB3D908F4010C9109A51C0E457BA8A66450DAF7DF6E1C051F724D0CEF9E206`. Exact preimage and complete authenticated diff for the three-file correction: Unknown here. Implementation and the two offline controls have recorded proof; actual applicable live publication remains outstanding. Do not reapply a historical patch to already changed sources.
