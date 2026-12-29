---
title: Check a movement addon
description: Select the Rust movement example on Windows x64 and read its worker and run results.
---

The movement experience selects `movement-rust` for both client and
server. This guide checks the addon in an isolated worker. It needs no
multiplayer session. The portable Windows pipeline is still under verification.

## Prepare the Windows checkout

Start in the root of a full Git checkout on Windows x64. Follow the
repository README for Git, the verified Xmake 3.1.3 distribution and
the two checkout-local Xmake directories. Keep the initial Xmake outside
the installation directory. Use `xmake ws test-list` to find
`native-guests/rust-shared-abi-v2` and its source file before installing
the guest tools. Listing does not execute the example.

For offline setup, stage verified archives in `.data/cache/downloads/`
and locked Cargo registry and Git inputs in `.data/cache/cargo/`.

```text
xmake ws --offline setup
xmake ws --offline doctor
```

For an authorized first download, create a local `setup.json` containing
`{"PopulateCargo":true}` and use `xmake ws --fetch --inputs=setup.json setup`
in place of offline setup. Keep the same offline doctor step.

Stop if setup or the toolchain check fails. Follow the repository's
test release rules before running the case.

## Run the Rust worker case

Select just the Rust example. The registered runner creates a fresh
directory and prints its location after `Verification records`.

```text
xmake ws --offline test-case native-guests/rust-shared-abi-v2
```

## Read the result

Open the printed directory under `.data/validation/verification/`. Use
the files from that run together.

1. Open `1-native-guests/rust-shared-abi-v2/result.json`. Look for
   `addon` equal to `movement-rust`, `result` equal to `pass`, and
   `expected`, `executed` and `passed` all equal to 51. Check that
   `worker_sha256` and `module_sha256` identify the worker and module.
2. Compare `1-native-guests/native-logs/worker-rust/stdout.log` with that
   result. The `CASES` line should list `V1` through `V16` followed by
   `R1` through `R35`. These cover 16 accepted requests and 35 deliberate
   refusals, with recovery after each refusal.
3. Open the top-level `result.json` for the same run. Require `result`
   to be `pass` there too. A missing, incomplete or diagnostic result
   leaves the check open.

This is one registered case with 51 exchanges. The other languages and
live multiplayer each need separate verification.
