---
title: Check a movement addon
description: Run the Rust movement example in the WRECKSHOP worker on Windows.
---

Open PowerShell 7.2 or newer at the root of a WRECKSHOP checkout on Windows x64.
On the first run, install the pinned tools and check that they are available.

```powershell
.\tools\wreckshop.ps1 setup
.\tools\wreckshop.ps1 doctor
```

Build the workspace and check the Rust movement example.

```powershell
.\tools\wreckshop.ps1 build
.\tools\wreckshop.ps1 check-addon movement-rust
```

Look for the worker result for `movement-rust`. This checks the addon in
isolation. A multiplayer session requires a separate test.

After the tools and dependencies are cached, append `-Offline` to repeat
the check without downloading dependencies.
