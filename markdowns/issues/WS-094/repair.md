# Repair

[Overview](README.md)

## Original finding

The Full fixture derived its expectation from the same projection it checked. Reproducibility reproduced a false pass when projection and annotation changed together.

## Correction

The composed fixture embedded fixed expected receipt and annotation values. Installed source 23AE0E8A contains the independently rehashed literals 91D608F7 and 3D04B243.

## Implementation references

The reviewed candidate fixture moved from `357B901C` to `ECDAEA12`; the installed historical source was verified separately as `23AE0E8A`. The change replaces self-derived expectations with literal receipt and annotation bytes rooted in `91D608F7` and `3D04B243`. `tools/pipeline/domains/gameplay/plan/materialize.lua` retains the portable annotation digest. The exact historical installed fixture path and full installed digest are Unknown. The historical candidate identities do not name the current portable source.
