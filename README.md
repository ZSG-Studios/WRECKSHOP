# WRECKSHOP

WRECKSHOP is a multiplayer sandbox where creators build original games and communities choose how to play them. A game mode can combine addons from different creators to change its tools, rules, interface, or presentation.

## Game modes and addons

- Publish game modes and addons independently. Addons declare their dependencies, the interfaces they use, and the capabilities they request. A single addon can work with multiple modes that expose compatible interfaces.
- Choose a separate addon set for each mode. A player controls their local session. A community server operator controls the shared session. Save and share those choices as mode profiles so another host can reproduce the setup.
- Let mode authors recommend supported setups and explain compatibility. Allow hosts to try other combinations when the addon meets the required interfaces and session policy. Show conflicts and missing dependencies before launch.
- Treat permission as separate from compatibility. Grant an addon only the capabilities allowed for that session. The server controls shared gameplay effects, and approved shader assets use the host's validation path.

## Engine and creator API

- Build the trusted host on Bevy, with Rapier for physics and Lightyear for multiplayer.
- Run game and addon code in isolated Wasmtime workers. Expose a versioned C ABI to Wasm guests and generate language bindings from a shared API definition.
- Expose selected Bevy capabilities through typed queries, validated commands, and bounded events. The host owns the live world, rendering, and server authority.
- Ship WESL shader assets alongside an addon's Wasm gameplay module. Addon code runs in Wasmtime and requests approved effects through the C ABI. Bevy compiles and runs shaders on the GPU after the host checks the declared stages and resource needs. The host controls GPU resource access.

## EGP-Wasm execution model

Use the [EGP-Wasm reference plan](<D:/Development/EGP-Wasm/PLAN.md>) and the [EGP technical specification](../PLAN%20FOR%20RUST/source%20plan/EGP-Technical-Specification.md#2--public-abi-and-isolated-execution) as the baseline. Adapt the trusted host to Bevy while preserving the reference guest behavior.

- Give each addon instance a private Wasmtime store, memory, and grants. Share verified compiled code where supported. Keep package identity, permissions, and resource budgets in the trusted broker.
- Use one versioned C ABI for C, C++, C#, JavaScript, Luau, Rust, TypeScript, and Zig. Generate bindings that present the same behavior and errors in each language. Run interpreters and managed runtime code inside their Wasm guests.
- Read authorized Bevy ECS snapshots and submit bounded command batches through opaque handles. Validate a whole batch before the host applies it at the appropriate point in Bevy's schedule. The server owns shared state and connects committed changes to Rapier and Lightyear.
- Start by running the unchanged EGP-Wasm movement fixture against the Bevy host. Compare successful moves, denied operations, stale handles, atomic rejection, worker recovery, and continued execution of another addon.

## Repository

Use one GitHub repository and one top-level Cargo workspace for WRECKSHOP code. Bring in patchable upstream projects as Git subtrees, record their exact commits, and test compatible updates together. Use Cargo to resolve and lock the other dependencies.
