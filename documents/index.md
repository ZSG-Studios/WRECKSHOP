---
title: WRECKSHOP
description: Build games from reusable addons. Check the Rust movement example on Windows x64 and follow Stage 1 verification.
template: splash
hero:
  title: WRECKSHOP
  tagline: A multiplayer game platform in development with Rust and Bevy.
  actions:
    - text: Check the Rust example
      link: /guides/check-an-addon/
      icon: right-arrow
---

## How it fits together

An **experience** selects the addons that define a game. An **addon** adds a
behavior such as movement. The **SDK** lets addons read game state and request
changes. A separate worker runs WebAssembly code, and the multiplayer server
decides which changes take effect.

## Try it on Windows x64

[Check the movement addon](/guides/check-an-addon/) to build the worker,
run the Rust example and verify its output in an isolated worker check.

## Development status

The ordinary Windows checkpoint at revision `48308d0c` passed 2,347 of 2,347
registered checks. Stage 1 remains in progress. Final Windows checks affected
by subsequent changes, dedicated hardware checks and multiplayer acceptance
are still open.
