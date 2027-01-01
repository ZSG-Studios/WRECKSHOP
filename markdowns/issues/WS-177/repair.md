# Repair

[Overview](README.md)

On 2026-12-30, the managed cache, build and packer started binding actual Cargo workspace member manifests. The root workspace included game, worker, packer and world members. The predispatch failure and watcher scope remained separately tracked until the Discovery and packer proofs ran. Native Guests integrated freshness `01A7D64A` and packer `59422258`; Test Infrastructure owned the collector and verification side.

## Applied source

Applied source references: [`tools/pipeline/domains/build/freshness.lua`](../../../tools/pipeline/domains/build/freshness.lua), postimage `01A7D64A8AD035F5A9565547EDAFE64FD19CAC1BE251089A8D16EFF32567B56F`, and [`tools/pipeline/domains/build/pack.lua`](../../../tools/pipeline/domains/build/pack.lua), postimage `594222587F8E350F00D27F71FE22D084EDFFEFA7FF399450B5C9FFACA1B30C37`. The closure records separate collector and production-watcher changes. Exact original hunk and matching original digest for each of those layers are Unknown.
