# Repair

[Overview](README.md)

## Original finding

The retained NET37 Contact pose join differed by 7.519 mm against the original 1 mm tolerance.

## Recorded correction

The matching CL35/AS21 path was exercised with published EN32 roles and PK30 pins in NET41. AS22 independently joined the selected application and extraction samples to the original rendered frames. Exact individual source correction digest: Unknown in the closure record.

## Dated repair record

2026-12-28: NET37 discrepancy retained; matching NET41 observations and AS22 review established the scoped correction. No current frame or display qualification is asserted.

## Public change references

Historical adoption base: 514206316272f87f36adf7be711e82b1d9e206b3. Client CL35 applied the reviewed CL34 change on 2026-12-28 at 22:34:17 UTC; Assets AS21 separately adopted the AS20 reader.

| Repository-relative path | Checked before SHA-256 | Installed after SHA-256 |
| --- | --- | --- |
| game/client/rendering/screenshot.rs | 23B20D74F4174C2A3CBFA9DDBBEAE96851557DEF47EC6ECCDFC0E9B38002A272 | 0A4D847C46765669F7F8FE30C5F16AA4705D06F89CFD169EE586D74C361158A0 |
| tools/tests/multiplayer/frames.ps1 | 0BF4741B5C2CE652E681FA2ACF91C4A0370F7AECE17608BA85BB54DAB230F357 | C5B2582C7598F2EF6A071CFDB30932F80F26DF109839B80CA5972F8194F98EA2 |

The producer records the post-interpolation application pose at the existing capture request after the frame increment and frame-control sample. Extraction and PNG observations remain independent. The reader joins that exact frame and identity, preserving the inclusive 1 mm limit. CL35 patch identity: 9CA1031742D7AA2372BE9EA3C1C33650422D19D26E5E1775C012EB79372DB933. AS21 passed 13 inert controls; those controls alone did not establish the later AS22 live join. These are historical checked source identities, not assertions that current files have these bytes.
