# The core game and its experiences

[Plan](README.md) · [Current source](audit.md#capability-findings) · [Runtime](runtime.md) · [Packages](packages.md) · [Source layout](../organization.md#engine-source-layout)

**The core game provides tools. Experiences decide how to use them.**
WRECKSHOP should run a racing game, a puzzle room or an empty project on a machine that has never installed Sandbox. Installing Sandbox adds one experience. Removing it leaves the core and other experiences usable.

## Where a feature belongs

| Owner | Builds | Example for a hinged door |
| --- | --- | --- |
| Bevy and the engine plugins | ECS, schedules, input, assets, UI, rendering, physics and networking | Entities, transforms, Rapier bodies and joint, Lightyear replication |
| Core game in `game/` | Reusable tools and services for every creator | Pick a surface, move a preview, validate anchors, connect bodies, observe joint angle, replicate and undo the change |
| Creator SDK in `sdk/` | Public, versioned data and operations implemented by the core | Documented units, handle types, query, joint request, result and change notification |
| Tool addon in `addons/<language>/<type>/` | A reusable interaction, packaged behavior or interface | Let the player pick two anchors, set a hinge limit and confirm placement |
| Sandbox in `experiences/sandbox/` | Its own realm profiles, policy, maps, default tool selection, HUD, sounds, assets and tests | Start in a workshop, offer the tool, choose starting parts and decide who may build |

The same joint operation can steer a vehicle or rotate a puzzle bridge. A creator can write a different tool or use the operation without a tool UI. If the SDK lacks a general operation, implement it in the appropriate core feature, document it and test it outside Sandbox. Keep a package's gameplay choices in the package.

## Native Bevy design

Build trusted features as small [Bevy plugins](../../engine/bevy/crates/bevy_app/src/plugin.rs) that register their own data, systems and tests. Compose the plugins once at app startup. Load a creator's experience as data, assets and Wasm using the registered features. Selecting an experience should never require compiling a custom game executable.

| Need | Bevy implementation to start with | What WRECKSHOP adds |
| --- | --- | --- |
| App roles | [Plugin groups](../../engine/bevy/crates/bevy_internal/src/default_plugins.rs) and explicit Cargo features | Shared contracts in both apps, role-specific endpoints, rendering only in graphical apps. Build a headless test with just the plugins used by the feature. |
| Live state | ECS components on entities, queries, resources and [relationships](../../engine/bevy/crates/bevy_ecs/src/relationship) | Stable external IDs, ownership and revision checks. Keep one authoritative copy of each simulated value. Use a Rapier constraint for a physical joint. A scene parent expresses a transform relationship. |
| Experience lifetime | [States](../../engine/bevy/crates/bevy_state/src/lib.rs), entry and exit systems, [scoped entities](../../engine/bevy/crates/bevy_state/src/state_scoped.rs) | Resolve, load, run, leave and recover a session. Release session assets, guest stores, jobs, subscriptions and input capture on exit. Keep platform menus usable after a failed load. |
| Actions and feedback | [Messages](../../engine/bevy/crates/bevy_ecs/src/message/mod.rs) for buffered work, [events and observers](../../engine/bevy/crates/bevy_ecs/src/event/mod.rs) for focused reactions | Correlate intents to confirmed ticks and route results to eligible consumers. Keep durable receipts separately. Do not rely on observer order for authority. |
| Timing | [Fixed schedules](../../engine/bevy/crates/bevy_app/src/main_schedule.rs), ordered system sets, Rapier's fixed hook and Lightyear ticks | Order the few boundaries that require it. Let Bevy parallelize independent systems. Keep input sampling and presentation independent of the number of fixed steps per frame. |
| Content | `AssetServer`, typed asset handles, glTF, Bevy scenes and [custom loaders](../../engine/bevy/examples/asset/custom_asset.rs) for missing formats | Resolve package-local asset identities, map creator metadata and validate references. Cook shared gameplay data once. Load the appropriate visual assets per client. |
| Multiplayer | Lightyear endpoints, protocol registration and the bundled Replicon backend | Select replicating components, audience, authority and correction rules. Start with server physics and interpolated views. Add prediction only where measurements justify it. |
| Extension | Native systems apply checked gameplay operations to the world | Give Wasm a bounded view and typed intents. Keep fixed ABI layouts at the guest boundary. Internal components, queries and systems remain ordinary Rust and Bevy code. |

Use ordinary systems for internal behavior. Add an SDK operation when a creator needs it. Keep Bevy responsible for scheduling, body poses in the existing physics integration, rendering in the existing render path and synchronization in Lightyear. Avoid a parallel world model, a general event bus or a second plugin framework.

## Make the separation testable

1. **Generalize selection.** Today's [catalog](../../game/runtime/addon-host/mod.rs) embeds one experience, checks the literal ID `movement`, requires at least one addon and formats movement-specific paths. Keep these checks in fixture tests. Resolve the requested experience and its actual realm profiles in the general path. Keep offline catalog inspection available.
2. **Start empty.** Load a minimal experience with no selected addons or Sandbox resources. Exercise the platform menu, a test camera and session exit. A missing required provider must identify the dependency. Never silently load Sandbox as a fallback.
3. **Run movement.** Use the same platform binaries to load [movement](../../experiences/movement/experience.toml) with the Rust module and perform the [two-client proof](runtime.md#first-playable-session). The lane, sensor placement and movement defaults come from this fixture. No special-case game mode belongs in the platform loop.
4. **Install Sandbox independently.** Resolve its declared packages, build the gate and replace its tool using a normal profile. Load a vehicle course using the same general joint operation and a different tool. Test refusal of the same unauthorized operation in both.
5. **Switch and remove.** Leave the world and start the blank experience again. Check for leaked entities, constraints, handlers, camera state, UI, guest work or inputs. Repeat on a clean installation without the Sandbox package. Preserve saves and other packages. Record core, addon and experience results separately.

These are planned checks. The existing checkout contains movement fixtures. It has no packaged Sandbox or live experience switcher yet.
