# Repair

[Overview](README.md)

Shared and Server bind baseline to the original role, entity, admission and epoch. Enforce actual prior admission and first original publication, separately for both legs.

## Source changes and identities

Installed fixture rule: match the original admitted peer/player/epoch, require integer admission before the specified cutoff, bind the first baseline to that registration and require publication sequence after admission. The isolated historical proof also used a private older reader copy; it is not a tracked before-image. Exact earliest tracked patch identity is Unknown.

Public source readback:

- `tools/pipeline/domains/gameplay/trial/finish.lua` at `DAA4CF3E6298690A5F79CD3FE4924112320FE994FD3F049BF75BCCE037983B44`.
- `tools/pipeline/domains/gameplay/trial/ledger.lua` at `BCEC496FC1AA1D73174A878E04F2E4554B22F66708C6C4EF6D72BD36B5A005B9`.
- `tools/tests/suites/gameplay-trial-baselines/suite.json` at `C5568E17F3223458085B8AEE9534476E9A5B41DEB0FAAF08C41D1538F0559D00`.
