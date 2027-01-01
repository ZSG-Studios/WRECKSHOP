# WS-264 — Website build misdecoded Git file names

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Addons

**Closed UTC** 2027-01-01

**Archive UTC** 2027-01-01

## Finding

Git evidence for the website build decoded file-name output incorrectly. The homepage failure `29A03103`, original evidence `CADB335C`, and same-cause Rust guide and search-index failures were retained.

## Repair and review

[Repair](repair.md) · [Review](review.md)

Read Git's NUL-delimited listing as bytes and preserve file-name boundaries. The installed `evidence.lua` was `553C95C3`. The source collector was also updated to account for the website inputs. Testing and Warden reviewed the saved correction and the native receipt join.

## Verification

[Verification](verification.md)

Website `A5F9668F` passed 4/4, including the genuine missing-lock refusal `5CF1379E`. Discovery `A3E2D856` passed the Unicode listing regression against actual Git output. Native receipt `8200CFD3` bound 25 effective inputs and 29 outputs, including homepage, Rust guide and search index. The outer selection alone did not establish those website inputs.

## History

The grouped Warden history carries a 2026-12-31 date label for MAIN's grouped closure after the E rerun. 2027-01-01 — Warden recovered the retained native input and output join. The separate capture-cleanup follow-up was outside this closure.

2027-01-01 UTC archive date correction. The original website run A5F9668F finished at 00:06:43 UTC on 2027-01-01. A3E2D856 retained the passing Unicode selection later that UTC day, and Warden joined the effective site inputs and outputs at 00:15:23 UTC. The saved F register was independently read by 00:48:59 UTC with this issue removed. The grouped date label is retained as history. The qualifying original and the saved closure readback bound the closure to 2027-01-01 UTC.
