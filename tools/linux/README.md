# Linux x64 CPU and headless toolchain

**Execution deferred under [D-25](../../markdowns/plan/decisions.md).**
Prepare Linux x64 source alongside Windows x64 and Apple silicon macOS.
Verify Windows first. Linux qualification remains separate from Stage 1.

## Shared workspace route

Use a full checkout on main when Linux qualification resumes. Start
with independently verified Xmake 3.1.3 outside the installation it
populates. Follow the [host prerequisites](../pipeline/domains/build/README.md#bootstrap)
and [Linux pins](../pipeline/backends/linux/toolchain.json). Stage the
archives in `.data/linux/cache/downloads/` and locked Cargo registry and
Git inputs in `.data/linux/cargo/`. Use the [setup options](../../markdowns/skills/tooling.md#choose-the-smallest-relevant-command)
for separately authorized downloads.

For primary native work, prepare `host.json` with the absolute reviewed
compiler driver in `Linker` and its digest in `LinkerSha256`. For
`cpu-inputs.json` in the example below, nest these values under
`build-linux-cpu` in a local input file outside the suite registry.
Eligible CPU commands also accept the paired `--linker=<absolute-path>`
and `--linker-sha256=<digest>` flags in place of the host file.

```text
xmake ws --offline setup
xmake ws --offline doctor
xmake ws --offline --inputs=host.json build-server
xmake ws --offline --inputs=host.json build-worker
xmake ws --offline --test-inputs=cpu-inputs.json test-suite build-linux-cpu
```

The [registered CPU subset](../tests/suites/build-linux-cpu/suite.json)
selects `role-graph`, `check-rust-worker` and `startup-blank`. The latter
two use the existing worker and headless server respectively. Preserve
their identities. Run `test-server`, `test-worker` and `test-world`
separately with the reviewed host inputs when admitted. A headless
startup cannot qualify the graphical lifetime checks or a live session.
[Isolated Linux steps](../../markdowns/organization.md#native-unix-slots)
are limited to offline setup and doctor. They require their own reviewed
tool records and never use the primary build as isolated evidence.

## Historical bootstrap

The [pre-migration instructions](https://github.com/ZSG-Studios/WRECKSHOP/blob/305459cd8e103b65a2d7c4fe1e402a0e373acfe4/tools/linux/README.md#legacy-qualification-record) remain in Git for comparison. The Linux task delegates to the [shared entry point](../pipeline/core/entry.lua).
