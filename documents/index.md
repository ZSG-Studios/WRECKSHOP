---
title: WRECKSHOP
description: Learn how a WRECKSHOP experience selects addons and check the Rust movement example on Windows.
template: splash
hero:
  title: WRECKSHOP
  tagline: Run a movement addon and see how it fits into a multiplayer game.
  actions:
    - text: Check the Rust example
      link: /guides/check-an-addon/
      icon: right-arrow
---

## What does an addon do?

An **experience** brings together the rules and tools for a game. Each **addon**
supplies a behavior. In the movement example, the experience selects a Rust
addon compiled to WebAssembly. A separate worker runs it.

The **SDK** gives addons a common way to read game state and request changes.
The server decides which changes take effect in a multiplayer session.

## Try it on Windows

[Check the movement addon](/guides/check-an-addon/) to build the worker,
run the example and verify its output without setting up a multiplayer session.
