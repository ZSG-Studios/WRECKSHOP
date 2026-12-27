---
title: Check a movement addon
description: Run the Rust movement example in the WRECKSHOP worker on Windows.
---

Use a full Git clone on Windows x64. Open PowerShell 7.2 or newer at the
checkout root with `git`, `curl.exe` and `tar.exe` on `PATH`. Start online so
the launcher can download the pinned tools and Cargo can cache dependencies.
If setup stops with `Git is not on Path. Install Git for Windows.`, install it
and open a new PowerShell window.

```powershell
.\tools\xmake.ps1 setup
.\tools\xmake.ps1 doctor
```

Build the worker and check the Rust movement example.

```powershell
.\tools\xmake.ps1 check-addon movement-rust
```

Use the run name printed by the launcher to open
`.data/validation/addons/rust/movement/<run>/result.json` and
`.data/logs/addons/rust/movement/<run>/test.log`. The aggregate receipt at
`.data/validation/workspace/addons/<run>/result.json` links to the addon and
worker build receipts. This fixture runs in isolation. A multiplayer session
requires a separate test.

After the online check succeeds, run
`.\tools\xmake.ps1 --offline check-addon movement-rust` to repeat it offline.
Put `--offline` before the command.
