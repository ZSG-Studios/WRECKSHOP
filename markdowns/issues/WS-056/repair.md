# Repair

[Overview](README.md)

**2026-12-29** The original delivery was a project-owned offline tool with versioned configuration and repeatable initial self-test. It inspected fixture behavior without creating a network session.

## Patch and source record

**Historical applied sources.** The three Rust files under `tools/tests/multiplayer/simulator/` were `main.rs` (`FBBCD1CC`), `simulator.rs` (`B0FCB4A9`) and `cases.rs` (`0B888352`). QA49 installed the exact reviewed files on 2026-12-29 before TB48's single registered Windows invocation. The executable gained a versioned offline identity and seeded fixture self-test on the matching installed bytes, artifact `A81008B6`. Separate preimages for the three files and the exact registration-script delta are Unknown.
