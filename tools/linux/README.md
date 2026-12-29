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

## Legacy qualification record

The PowerShell steps and output paths below describe the previous Linux
bootstrap. Keep them for comparison and rollback only. The current
`xmake linux` spelling delegates to the same [entry](../pipeline/core/entry.lua)
as `xmake ws`. It does not run `bootstrap.sh` or require the old shell.

The archive pins come from the [dated Rust distribution manifest](https://static.rust-lang.org/dist/2026-12-24/channel-rust-1.101.0.toml), the [PowerShell 7.6.0 release](https://github.com/PowerShell/PowerShell/releases/tag/v7.6.0), and the [Xmake 3.1.3 release](https://github.com/xmake-io/xmake/releases/tag/v3.1.3).

Stage the six exact archive files from `toolchain.psd1` in
`.data/linux/cache/downloads/`. Bootstrap from the Fedora console using
`sh`, GNU tar with gzip and xz support, sha256sum, and chmod. The script
verifies and starts the staged PowerShell archive. The host supplies the
native runtime libraries for the pinned tools. Qualify the host image and its
native C toolchain, linker and glibc development packages before building.
Record their package versions and provenance with the build evidence.

```sh
/bin/sh tools/linux/bootstrap.sh
root=$(pwd -P)
linux_xmake() {
  XMAKE_GLOBALDIR="$root/.data/linux/cache/xmake" \
    XMAKE_CONFIGDIR="$root/.data/linux/target/xmake" \
    "$root/.data/linux/tools/xmake" linux -P "$root" "$@"
}
linux_xmake doctor
```

Setup verifies the staged archives before extraction, publishes the install
at `.data/linux/tools/`, and keeps a partial install for diagnosis on failure.
Doctor verifies the selected executable hashes and probes the native tools,
bundled LLD, and native and Wasm standard libraries. Bootstrap requires no
network access or host package changes.

The old bootstrap installed Xmake as part of its output. Reconcile any
complete or partial installation separately before reuse.

Seed the reviewed locked Cargo cache at `.data/linux/cargo/` before collecting
the graph or building. Pass the absolute path and SHA-256 of the qualified
native C compiler driver. Leave `WRECKSHOP_VALIDATION_SLOT` unset. Set
`CARGO_BUILD_JOBS` for the current process when the run reserves a job limit.

```sh
linux_cpu() {
  linux_xmake --linker="$qualified_driver" --linker-sha256="$qualified_sha256" "$1"
}
linux_cpu role-graph
linux_cpu build-server
linux_cpu build-worker
linux_cpu test-server
linux_cpu test-worker
linux_cpu test-world
linux_cpu check-rust-worker
linux_cpu startup-blank
```

Every CPU invocation runs doctor. The graph captures two locked offline Cargo
trees for `x86_64-unknown-linux-gnu`. The server uses only the server feature.
The default client is a dependency graph control and requires no client
build or graphics. Keep the graph output and exit with the run logs.

Cargo builds and tests use one package per invocation. The role executables
are `wreckshop` and `wreckshop-worker` under
`.data/linux/target/headless/x86_64-unknown-linux-gnu/debug/`. They are adjacent
for later server launches. World tests use `.data/linux/target/world/`.
`check-rust-worker` compiles the first-party Rust fixture to
`.data/linux/target/guests/movement-rust.wasm`. It invokes the existing Linux
worker with `--check-addon direct`, checks the frozen ABI v2 cases and prints
the two artifact hashes. `startup-blank` uses the existing server-only binary
and checks the frozen headless startup output.

For the later separately approved cross-OS session, the server CLI uses
`--host <experience> <bind> <session-dir>` and the Windows client uses
`--join <experience> <server> <connection-file>`. Keep the approved connection
workflow and recorder separate from these CPU checks. No session, Linux
graphics or other native guest toolchain is qualified by this command list.
