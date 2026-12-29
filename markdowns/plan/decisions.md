# Decisions

[Plan](README.md) · [Check order](delivery.md) · [Team procedure](../team.md)

Zachary made these choices. An answer settles the choice. The linked checks
still have to prove it. Voice takes any new question to Zachary and MAIN
records the answer here with its date, then updates the linked section.

For unresolved choices, use the [team procedure](../team.md#set-up-a-session).
The [tooling decision of 29 December 2026](audit.md#build-readiness) clarifies
D-25. Prepare all three desktop backends together. Windows x64 remains the
first verification target. Linux x64 and Apple silicon macOS execution stay
deferred to their respective qualification windows.

## Answered

| ID | Answered | Answer | Section |
| --- | --- | --- | --- |
| D-01 | 27 December 2026 | A disaster may lose at most about five minutes of world progress. Keep hourly backups for a day and daily ones for 30 days. The world owner may roll back and may let trusted co-administrators do so. Log every rollback. | [Backup and rollback](packages.md#backup-and-world-rollback) |
| D-02 | 27 December 2026 | Each experience's developer decides what happens when the host drops out. WRECKSHOP supplies the tools and still guarantees that two hosts never own one session. | [Hosting](packages.md#hosting-and-community) |
| D-03 | 27 December 2026 | A relay ships with 1.0. WRECKSHOP runs and pays for its own service. Developers may use it or supply their own through the SDK. | [Hosting](packages.md#hosting-and-community) |
| D-04 | 27 December 2026 | Zachary operates the hosted services. No budget is set at this stage. | [Hosting](packages.md#hosting-and-community) |
| D-05 | 27 December 2026 | Hosted services are for ages 13 and up and offered worldwide. Players can see, export and delete their account data. Addons and experiences carry their own age ratings, and the highest one applies. | [Privacy](packages.md#privacy-and-personal-data) · [Age ratings](packages.md#age-ratings) |
| D-06 | 27 December 2026 | Built-in anti-cheat covers every listed [kind of cheating](core.md#what-anti-cheat-covers) at launch. It uses no kernel component, can be updated as cheats change and gives addon and experience makers tools to protect their own modes. Public claims name only what FAIR-01 has shown. | [Fair play](core.md#fair-play) |
| D-07 | 27 December 2026 | Only the game itself is signed, and Zachary holds the keys and accounts. Addon and experience makers need no key. Verify every package by its exact digest. Players and hosts learn about a blocked release when they next connect. | [Distribution](packages.md#distribution) |
| D-08 | 27 December 2026 | Ship a critical security fix within 24 to 48 hours of confirming it is a real security issue. Ship other security fixes within seven days. Support only the latest version. Everyone updates to keep playing online. Older versions get no fixes. Existing saves, projects and addons keep their [migration checks](acceptance.md#release-and-compatibility) so they can move forward. | [Upstreams](../upstreams.md) |
| D-09 | 27 December 2026 | Launch may ship the pinned Bevy revision, development snapshot or not. Freeze it before launch. Review engine updates about every quarter. | [Upstreams](../upstreams.md) |
| D-10 | 27 December 2026 | Build Windows with LLVM. Depend on neither the Microsoft toolchain nor GNU. The target is `x86_64-pc-windows-gnullvm`. This is a switch, not a trial. Remove the GNU target in the same change and keep no fallback. | [Native integration](libraries.md#native-integration) |
| D-11 | 27 December 2026 | Use `addons/`, `experiences/`, `content/` and `editor-tools/`. There is no `modes/` folder. A game mode lives in `experiences/`. | [Package layout](../design.md#package-layout) |
| D-12 | 27 December 2026 | Local builds and checks come first. Hosted GitHub builds may run as an extra check. | [Build readiness](audit.md#build-readiness) |
| D-13 | 27 December 2026 | Keep unreleased builds in draft GitHub releases, visible only to maintainers, with a copy on a second drive. | [Build readiness](audit.md#build-readiness) |
| D-14 | 27 December 2026 | C# has no 2 MiB requirement or target. Measure and report its real memory use. | [Performance](acceptance.md#performance-method) |
| D-15 | 27 December 2026 | Use `wreck_` everywhere and drop `egp_`, including in the movement code and all nine examples retained by D-22. The version 2 record layout and behavior stay the same. | [ABI](abi.md) |
| D-16 | 27 December 2026 | Launch in English with every string ready for translation. | [Localization](packages.md#localization) |
| D-17 | 27 December 2026 | No split-screen. One local player per client. | [World services](runtime.md#world-services) |
| D-18 | Revised 28 December 2026 | Build the standalone Rust editor directly on the pinned Bevy stack. Use Bevy UI and Feathers for authoring and the same Bevy app for the viewport, picking and input. This replaces the 27 December desktop shell decision. Keep creator extensions on the public Wasm authoring API. Verify the native workspace under EDIT-01. | [First viewport](editor.md#first-viewport) |
| D-19 | 27 December 2026 | Ratings are 13+, 16+ and 18+. Creators rate their own work, moderators can correct a rating and players enter a birth date. | [Age ratings](packages.md#age-ratings) |
| D-20 | 27 December 2026 | The repository is public. The SDK, addons, experiences, tools, guides and other work are open source under MIT or Apache 2.0. The game and editor are source available under PolyForm Shield 1.0.0: people may read, change and contribute, but not repackage or sell a competing copy. Private anti-cheat tuning and server secrets never enter the repository. | [Licenses](../../LICENSE.md) |
| D-21 | 27 December 2026 | Build one implementation of each thing and make it work. Remove what it replaces in the same change. Keep no second option, alias or fallback path. A stage is finished only when it is completely done. | [Selection order](libraries.md#selection-order) |
| D-22 | 27 December 2026 | Guests are WebAssembly built from nine languages: Rust, C, C++, Zig, Odin, C3, AssemblyScript, C# and Luau. JavaScript, TypeScript and the QuickJS runtime are removed with no replacement. C# and Luau keep their runtimes inside the Wasm sandbox, so their developers can still make addons. Nine languages is final. Node is only a build tool, for AssemblyScript and the website. | [Language scope](runtime.md#creator-api-and-networking) |
| D-23 | 29 December 2026 | Start independent functional work in parallel without a global slot or fixed build count. Protect shared writers, captured inputs and actual resource limits. Only performance measurements reserve quiet windows. Record concurrent load. | [Build capacity and acceptance](../team.md#build-capacity-and-acceptance) |
| D-24 | 28 December 2026 | Use Xmake to prepare the Rust worker and Rust .NET packer as separate locked package builds before the C# path comparison. Use two clean fixture and output roots on main and compare the shared Mono image and guest package in each. Verify failure handling before switching the runner. | [Build readiness](audit.md#build-readiness) |
| D-25 | 28 December 2026 | Focus current development and validation on Windows x64, including headless servers. Keep platform-specific code in its owning adapter. Defer Linux execution to platform qualification. Retain Windows and Linux for launch and the existing Mac and mobile follow-ups. | [Products and systems](README.md#products-and-systems) |
| D-26 | 28 December 2026 | Require a beginner-friendly SDK in all nine languages. Keep Wasm transport internal, ordinary gameplay editable in the chosen language and advanced options discoverable separately. Require hands-on checks before claiming usability. | [Creator usability](sdk-tests.md#creator-usability) |
| D-27 | 28 December 2026 | Finish Windows Stage 1 and record its completion first. On resume, prove the SDK foundation with all nine editable movement starters before Stage 2 features. Keep later live and installed SDK acceptance separate. | [Stage 1 completion](acceptance.md#stage-1-completion) and [SDK foundation](acceptance.md#sdk-foundation) |
| D-28 | 28 December 2026 | Define shared SDK fields and functions once per feature. Generate all nine language interfaces, isolate language-specific fixes and verify compatibility before publishing updates. | [Change workflow](abi.md#changing-a-field-or-function) and [regression checks](sdk-tests.md#binding-changes) |
| D-29 | 29 December 2026 | Filter movement observations per player. Preserve A’s true position and confirmed contact cue when the corresponding field is hidden from B. Exercise addon denial separately. | [Session policy](runtime.md#session-policy-for-the-test) |
| D-30 | 29 December 2026 | Keep the real Windows headless server and worker checks in Stage 1. Move only the test with no display or audio device available to Windows release qualification. | [Role builds](runtime.md#role-builds) |
| D-31 | 29 December 2026 | Verify the network simulator is available in Stage 1 alongside normal and disrupted gameplay. Keep full transport qualification at R4. | [First playable session](runtime.md#first-playable-session) |
