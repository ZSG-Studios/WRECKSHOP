---
title: Check a movement addon
description: Select the Rust movement example on Windows x64 and read its worker and run results.
---

The movement experience selects `movement-rust` for both client and
server. This guide checks the addon in an isolated worker. It needs no
multiplayer session.

## Prepare the Windows checkout

Start at the root of a full Git checkout on Windows x64. Use Git for
Windows and a verified Xmake 3.1.3 installed outside the directory setup
will populate. Set `XMAKE_GLOBALDIR` to the absolute path of
`.data/cache/xmake` and `XMAKE_CONFIGDIR` to the absolute path of
`.data/build/xmake` for this shell. Restore their previous values when
finished.

Run `xmake ws test-list` and find `native-guests/rust-shared-abi-v2`.
Listing needs neither Cargo nor a guest SDK and runs no cases.

For offline setup, stage verified archives in `.data/cache/downloads/`
and locked Cargo registry and Git inputs in `.data/cache/cargo/`. Include the pinned Windows tools and Rust host and Wasm components.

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
   `worker_sha256` and `module_sha256` identify the worker and module, and
   that `log_sha256` matches the SHA-256 of the worker log below.
2. Compare `1-native-guests/native-logs/worker-rust/stdout.log` with that
   result. The `CASES` line should list `V1` through `V16` followed by
   `R1` through `R35`. These cover 16 accepted requests and 35 deliberate
   refusals, with recovery after each refusal.
3. Open the top-level `result.json` for the same run. Require `result`
   to be `pass` there too. A missing, incomplete or diagnostic result
   leaves the check open.

This is one registered case with 51 exchanges. The other languages and
live multiplayer each need separate verification.
