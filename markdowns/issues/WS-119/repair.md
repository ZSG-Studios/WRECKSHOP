# Repair

[Overview](README.md)

## Recorded finding and cause

The proposed contact startup asked for an A script hash before Host startup even though the running original Host supplies the script anchor.

## Recorded correction

contact_startup.lua waits for the original Host anchor and A assignment before B. Current source identity is 7CB724201BE38455D1CE75F9F86E4D59AFE5E0462EE553525CA492D61D49DABF. Independent review identity for those exact current bytes: Unknown. Preserve A-first order and the original slot requirement; no new scheduling or admission rule is introduced.

## Record date

2027-01-01: Preserved from the issue overview without changing original evidence scope. Applicable historical dates and identities remain in the overview and verification record.

## Public change references

Public owner target: `tools/pipeline/domains/daybreak/contact_startup.lua`, checked current identity `7CB724201BE38455D1CE75F9F86E4D59AFE5E0462EE553525CA492D61D49DABF`. The installed source waits for the original Host anchor and A assignment before requesting B, resolving the circular pre-Host script-hash requirement. Exact authenticated preimage, original diff and independent review digest for these exact bytes: Unknown in the retained intake. Treat source presence as integrated preparation, not as the missing original runtime order or closure proof. No new startup script or alternative route is authored here.
