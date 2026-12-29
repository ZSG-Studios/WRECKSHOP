# Experiences

The [core game](../game) supplies the platform and general tools. Each
experience chooses its own gameplay and content through the [public SDK](../sdk/README.md).
The planned `experiences/sandbox/` follows the same package and permission
rules as an independently authored experience. Its maps, presets and default
tools belong to the package. Keep other experiences runnable without it.
See [core game and Sandbox](../markdowns/design.md#core-game-and-sandbox).

All gameplay here follows the [Wasm gameplay boundary](../markdowns/plan/core.md#wasm-gameplay-boundary),
including first-party projects written in Rust. Keep profiles declarative.
An experience can select existing packages without supplying its own code.
If an operation is missing, request a reusable public SDK operation instead
of adding an experience-specific Bevy plugin.

Game modes live here too. A mode shared by several experiences is its own
package with its own ID, version and tests. See the
[package folders](../markdowns/design.md#package-layout). The
[blank experience](blank/experience.toml) selects no mode or addons.
Its [startup checks](../markdowns/plan/results/CORE-00.md) exercise
startup and shutdown without a guest.

An experience selects a game mode and addons by ID. The local
[movement example](movement/experience.toml) selects the movement mode and
[the Rust movement addon](../addons/rust/movement/addon.toml) for both realms.

| File | Purpose |
| --- | --- |
| [experience.toml](movement/experience.toml) | Experience ID, version, game mode and selected addon IDs |
| [shared/profile.toml](movement/shared/profile.toml) | Game mode shared by both realms |
| [client/profile.toml](movement/client/profile.toml) | Addons selected for the client |
| [server/profile.toml](movement/server/profile.toml) | Addons selected for the server |

Each addon profile resolves its module from the addon package root. Both
movement profiles use the same shared source. The profiles describe local
composition. They do not start a session or run guest code. The
[worker checks](../markdowns/wasm.md) exercise individual movement fixtures.

Keep experience-specific maps, assets and tests under the experience folder.
Follow the [organization plan](../markdowns/organization.md) for generated results.
