# Repair

[Overview](README.md)

**2026-12-30.** Tooling & Builds and Toolchains moved public setup validation before environment creation and rechecked all seven manifest and lockfile pairs inside the setup lock before installation or fetch. The individual locked/offline fetch checks continue to apply.

## Source identities

- `tools/pipeline/core/build.lua` `93041EBF` preflights public setup and doctor before environment resolution. `tools/pipeline/domains/build/installation.lua` `79062C92` repeats validation of all seven pairs under the setup lock.
- `tools/pipeline/domains/build/target_tools.lua` `3609E920` and `tools/tests/suites/build-target/cases/install-keeps-old-on-failure.json` `84DEE631` bind the real dispatcher refusal checks. These are reviewed installed identities. Original source preimages and exact commit are Unknown.
