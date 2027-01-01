# WS-056 — Provide a versioned offline multiplayer simulator

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Test Infrastructure and QA

**Closed UTC** 2026-12-29

**Archive UTC** 2026-12-29

## Finding

The offline oracle existed, but the project did not yet have a verified versioned simulator executable available through its registered Windows route.

## Repair and review

QA48 delivered the project-owned Rust simulator and QA49 installed three reviewed inputs. Shared independently reviewed the source. TB48 performed the single registered Windows build and self-test.

## Verification

QA49 verified receipt `4DF2C889`, artifact `A81008B6`, all 13 inputs and the Rust 1.101.0 Windows x64 target and linker. The native executable reported five baseline and six seeded ordered deliveries, including a dropped event and a duplicate. The unsupported-operation refusal was also checked. The registered runner took 1.131 seconds. Four Rust unit cases were not separately executed. Ordinary and impaired gameplay comparisons and later R4 transport remained separate.

## History

2026-12-29 01:59 UTC. Closed at offline executable availability. The first documented gap to independent verdict took 2,012.758 seconds.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
