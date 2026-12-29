---
title: Check a movement addon
description: Run the Rust movement example in the WRECKSHOP worker on Windows.
---

Start in the root of a full Git checkout on Windows x64 with Git and the
reviewed Xmake 3.1.3 distribution. The commands below use the workspace
task. Follow the repository README for Windows prerequisites. Stage
verified archives in `.data/cache/downloads/` and locked Cargo registry
and Git inputs in `.data/cache/cargo/`. Keep the initial Xmake outside
the installation directory. Stop if setup or the toolchain check fails.

```text
xmake ws --offline setup
xmake ws --offline doctor
```

For an authorized first download, create a local `setup.json` containing
`{"PopulateCargo":true}` and use `xmake ws --fetch --inputs=setup.json setup`
in place of offline setup. Keep the same offline doctor step.

With the toolchain and cache ready, select just the Rust example.

```text
xmake ws --offline test-case native-guests/rust-shared-abi-v2
```

Open the verification directory printed by the runner. In
`1-native-guests/rust-shared-abi-v2/result.json`, check that the addon is
`movement-rust`, all 51 cases passed and the worker and module hashes
are present. Expect 16 accepted cases, 35 refusals and a successful
recovery after each refusal. Compare `1-native-guests/native-logs/worker-rust/stdout.log`
with the recorded result. Check the final run verdict too. This fixture
runs in isolation. A multiplayer session requires a separate test.
