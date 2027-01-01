# Verification

[Overview](README.md)

## 2027-01-01 UTC · Remaining proof

QA Release owns released verification with helper/native owners. Preserve original failure and guard. Require qualified terminal, original stdout/stderr EOF/drain, confirmed child/endpoint closes and custody release only after those facts. Empty role jobs, no game process or credential removal cannot replace them.

Focused coverage: pre-ready failure, ready-before-submit, submitted-before-ReadClosed, partial result/acknowledgement, cancellation, terminal races and already-closed success, with unchanged allowance and identity checks. Missing/unqualified flush or transport must retain custody/evidence. Fresh original needs actual MAIN release, current preflight and independent review. No test, cleanup retry, closure or acceptance is granted here.

## 2027-01-01 UTC · Focused Lua ownership and isolated native helper controls

The offline owner-drain case passed 1/1 in 0C311B07-9D3A-40F4-8DC2-429C75F6EF76. The runner matched all 186 recorded source rows and drained with exit zero. Master E9656761 and carrier 27883D08 bind Full I/O E2061CE3 and fixture F6956BFB. The case exercises the Lua owner's cleanup and custody decisions using isolated fixture I/O.

Isolated native normal acknowledgement/drain (637A2112-7390-49D4-8A64-40D5CD797825, master 994FEDDA) and ready-before-submit EOF (B32DFD5F-5F6D-4AD4-8A17-6A8418C6EDC4, master E0DD9D86) each passed 1/1 with 196 matching source rows on the helper pinned as 2F0F32F8. The normal terminal qualified with native code 0 and the EOF terminal qualified with native code 40. Both retained terminal observations, subsequent stdout/stderr EOF, confirmed child and endpoint closure, and closed isolated fixture custody.

The original Full3 transaction still requires qualified terminal, drain, closure and exact custody evidence. Joined production Lua/native verification and the full-suite result remain pending under a separate MAIN release.
