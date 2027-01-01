# Third-party notices

WRECKSHOP uses the third-party software and assets below. Each keeps its own
license and copyright. The [WRECKSHOP licenses](LICENSE.md) do not replace them.

The Foundry face pack contains CC0 morphs and previews from the MakeHuman
Community Cheek 01, Ears 01 and Nose 01 packs. The [pack manifest](assets/packs/foundry_face.json)
credits each contributor. The prototype workwear and shoes use MakeHuman
[system assets](https://static.makehumancommunity.org/assets/assetpacks/makehuman_system_assets.html)
under CC0.

The [garage mechanic](assets/characters/garage-mechanic/README.md) uses the human
basemesh and system assets supplied by a local MakeHuman/MPFB 2.0.18
installation, under CC0 1.0: `male_worksuit01`, `shoes03`, `short01`,
`eyebrow001`, the `low-poly` eyes with the `brown` material and the
`middleage_asian_male` skin. The basemesh header credits Data Collection AB,
Joel Palmius and Jonas Hauquier. `garage-mechanic.blend` also embeds the
generated control script `Mechanic_Rig_ui.py`, which uses Blender Foundation
Rigify code under
[GPL-2.0-or-later](assets/characters/garage-mechanic/Rigify-GPL-2.0-or-later.txt).
That code keeps the GPL, not a WRECKSHOP license.

The Rust and website lists are generated from the lockfiles. After a dependency
change, run `xmake ws notices generate`. `xmake ws notices check` fails when the
lists no longer match, or when an engine revision or tool version written here
differs from its pin.

## Engine source in this repository

The six folders under `engine/` are squashed Git subtrees. Revisions are the
`git-subtree-split` commits. [Upstream source](markdowns/upstreams.md) records
why each local change exists.

| Folder | Upstream | Revision | License | Copyright, as the source states it | License files |
| --- | --- | --- | --- | --- | --- |
| `engine/bevy` | [bevyengine/bevy](https://github.com/bevyengine/bevy) | `46d71dcabb9d3f95c3ad6531ca5c3f1d2af0a37a` | MIT OR Apache-2.0 | The license files name no holder | `engine/bevy/LICENSE-MIT`, `LICENSE-APACHE` |
| `engine/bevy_replicon` | [simgine/bevy_replicon](https://github.com/simgine/bevy_replicon) | `6b8c5f49493baf1051c4448b3cb6b3e0a76f1736` | MIT OR Apache-2.0 | Copyright (c) 2023 Hennadii Chernyshchyk. Authors: Hennadii Chernyshchyk, koe | `engine/bevy_replicon/LICENSE-MIT`, `LICENSE-APACHE` |
| `engine/bevy_steamworks` | [HouraiTeahouse/bevy_steamworks](https://github.com/HouraiTeahouse/bevy_steamworks) | `649838f9fec757703a817b08d6fdfd66ad88cb3c` | MIT OR Apache-2.0 | Copyright 2021 James Liu | `engine/bevy_steamworks/LICENSE-MIT`, `LICENSE-APACHE` |
| `engine/lightyear` | [cBournhonesque/lightyear](https://github.com/cBournhonesque/lightyear) | `e9992b7bc47b0829fcdd38394092b9a690c44969` | MIT OR Apache-2.0 | The license files name no holder. Author: Charles Bournhonesque | `engine/lightyear/LICENSE-MIT`, `LICENSE-APACHE` |
| `engine/rapier` | [dimforge/rapier](https://github.com/dimforge/rapier) | `475caa3ff4646fd9a796b67d14116256f4962bc7` | Apache-2.0 | Copyright 2020 Sébastien Crozet | `engine/rapier/LICENSE` |
| `engine/wasmtime` | [bytecodealliance/wasmtime](https://github.com/bytecodealliance/wasmtime) | `85de7f208d80ddbce37ae7457bd836ed88af250c` | Apache-2.0 WITH LLVM-exception | The Wasmtime Project Developers | `engine/wasmtime/LICENSE` |

None of the six ships a `NOTICE` file.

Where an upstream offers MIT or Apache-2.0, WRECKSHOP may be used under either.

### Changes WRECKSHOP made

WRECKSHOP has changed these upstream files.

- `engine/bevy`: the root `Cargo.toml`, `benches/Cargo.toml`, `.gitattributes`,
  `examples/mobile/android/.gitattributes`, `crates/bevy_dylib/src/lib.rs`,
  `crates/bevy_render/src/lib.rs`, `lib.rs` and `state.rs` in
  `crates/bevy_winit/src`, and the `Cargo.toml` of `bevy_app`,
  `bevy_color`, `bevy_curve`, `bevy_derive`, `bevy_diagnostic`, `bevy_dylib`,
  `bevy_ecs`, `bevy_input`, `bevy_log`, `bevy_math`, `bevy_mesh`,
  `bevy_platform`, `bevy_ptr`, `bevy_reflect`, `bevy_render`, `bevy_shape`,
  `bevy_state`, `bevy_text`, `bevy_time`, `bevy_transform`, `bevy_ui`,
  `bevy_ui_widgets`, `bevy_utils` and `bevy_winit`. Also `task_pool.rs`,
  `executor.rs` and `thread_executor.rs` in `crates/bevy_tasks/src`, which also
  say so at the top of each file.
- `engine/rapier`: `bindings/bevy_rapier/src/plugin/plugin.rs`, which also says so
  at the top of the file.
- `engine/lightyear/crates`: `server.rs`, `server_plugin.rs` and `token.rs` in
  `connection/netcode/src`, `core/frame_interpolation/src/archetypes.rs`,
  `core/sync/src/timeline/input.rs`,
  `deterministic/deterministic_replication/src/archetypes.rs`,
  `replication/interpolation/src/archetypes.rs`,
  `replication/interpolation/src/timeline.rs`,
  `replication/prediction/src/archetypes.rs`,
  `replication/prediction/src/correction.rs` and `io/udp/src/endpoint.rs`.
  Also in `tests`: `Cargo.toml`,
  `src/protocol.rs`, `src/stepper.rs`, `src/client_server/mod.rs`,
  `src/client_server/input/mod.rs`,
  `src/client_server/prediction/correction.rs` and
  `src/host_server/input/mod.rs`.
- `engine/bevy_replicon/src`: `server.rs`, `server/allow_disabling.rs`,
  `server/replication_query.rs` and `shared/message/server_event.rs`.
- `engine/bevy_steamworks`: `Cargo.toml`.
- `engine/wasmtime`: removed `.gitmodules`, `crates/wizer/.gitmodules`,
  `tests/component-model`, `tests/spec_testsuite` and `tests/wasi-testsuite`.

### Third-party code inside the engine source

These carry their own notices in the named files. Keep them in place.

| Path under `engine/` | Origin |
| --- | --- |
| `bevy/crates/bevy_anti_alias/src/smaa/smaa.wesl` | SMAA, Jorge Jimenez and others |
| `bevy/crates/bevy_anti_alias/src/contrast_adaptive_sharpening/robust_contrast_adaptive_sharpening.wesl` | Advanced Micro Devices |
| `bevy/crates/bevy_pbr/src/atmosphere/bruneton_functions.wesl` | Eric Bruneton and INRIA |
| `bevy/crates/bevy_pbr/src/ssr/raymarch.wesl` | Tomasz Stachowiak |
| `bevy/crates/bevy_platform/src/collections/aligned_vec.rs` | David Koloski, MIT |
| `bevy/crates/bevy_color/src/palettes/tailwind.rs`, `bevy/tools/build-tailwind-palette` | Tailwind Labs |
| `bevy/crates/bevy_input/src/keyboard.rs`, `bevy/crates/bevy_window/src/cursor/system_cursor.rs` | W3C specification text |
| `bevy/examples/mobile/android/gradlew`, `gradlew.bat`, `gradle/wrapper/gradle-wrapper.jar` | Gradle, Apache-2.0 |
| `lightyear/book/mermaid.min.js` | Mermaid, Knut Sveidqvist and others, MIT |
| `wasmtime/docs/js/mermaid.min.11.6.0.js` | Mermaid and bundled libraries |

### Code adapted from other projects

These are the origins a keyword search of the engine source found. It is not a
complete list: code copied without a comment, or with wording the search did not
look for, is not here. Terms were read at the revision the comment cites, or else
at the revision in the download table below. One differs: the `wasm-tools` text
was read at `c42b6f1e`, while `single_inst_module.rs` cites `6c127a6`.

| Path under `engine/` | Origin | License and text |
| --- | --- | --- |
| `bevy/crates/bevy_pbr/src/meshlet/from_mesh.rs` | BVH build from [SparkyPotato/radiance](https://github.com/SparkyPotato/radiance) | [MIT](LICENSES/third-party/adapted/radiance-LICENSE.txt) |
| `bevy/crates/bevy_render/src/diagnostic/tracy_gpu.rs` | [Wumpf/wgpu-profiler](https://github.com/Wumpf/wgpu-profiler) | [Apache-2.0](LICENSES/third-party/adapted/wgpu-profiler-LICENSE-APACHE.txt) or [MIT](LICENSES/third-party/adapted/wgpu-profiler-LICENSE-MIT.txt) |
| `bevy/crates/bevy_core_pipeline/src/tonemapping.wesl` | PBR Neutral, [KhronosGroup/ToneMapping](https://github.com/KhronosGroup/ToneMapping) | [Apache-2.0](LICENSES/third-party/adapted/khronos-tonemapping-LICENSE.md) |
| `bevy/crates/bevy_pbr/src/transmission.wesl` | [KhronosGroup/glTF-Sample-Renderer](https://github.com/KhronosGroup/glTF-Sample-Renderer) | [Apache-2.0](LICENSES/third-party/adapted/gltf-sample-renderer-LICENSE.md) |
| `bevy/crates/bevy_core_pipeline/src/mip_generation/downsample.wesl` | AMD FidelityFX SDK `c16b1d28` | [MIT, AMD](LICENSES/third-party/adapted/fidelityfx-c16b1d28-LICENSE.txt) |
| `bevy/crates/bevy_core_pipeline/src/mip_generation/experimental/downsample_depth.wesl` | AMD FidelityFX SDK `d7531ae4` | [MIT, AMD](LICENSES/third-party/adapted/fidelityfx-d7531ae4-LICENSE.txt) |
| `bevy/crates/bevy_core_pipeline/src/tonemapping/luts/tony_mc_mapface.ktx2` | [h3r2tic/tony-mc-mapface](https://github.com/h3r2tic/tony-mc-mapface) | Apache-2.0 or [MIT](LICENSES/third-party/adapted/tony-mc-mapface-LICENSE-MIT.txt) |
| `bevy/crates/bevy_color/src/okcolor_convert.rs` and its port in `bevy/crates/bevy_render/src/color_operations.wesl` | Björn Ottosson, `ok_color.h` | [MIT](LICENSES/third-party/adapted/bottosson-ok_color-h.txt) |
| `bevy/crates/bevy_platform/src/dirs/windows.rs` | [dirs-dev/dirs-sys-rs](https://github.com/dirs-dev/dirs-sys-rs) | [MIT](LICENSES/third-party/adapted/dirs-sys-LICENSE-MIT.txt) or Apache-2.0 |
| `lightyear/crates/io/webtransport/src/client.rs` | Test helper from [briansmith/ring](https://github.com/briansmith/ring) | [ISC-style, Brian Smith](LICENSES/third-party/adapted/ring-test-rs.txt) |
| `rapier/src/data/arena.rs` | [fitzgen/generational-arena](https://github.com/fitzgen/generational-arena) | [MPL-2.0](LICENSES/third-party/adapted/generational-arena-LICENSE.txt), see [open items](#open-items) |
| `rapier/website/src/theme/DocItem/Layout` | Docusaurus theme, Facebook | [MIT](LICENSES/third-party/adapted/docusaurus-LICENSE.txt) |
| `rapier/website/static/benchmarks3d/index.js` | Built bundle with OpenJS and Underscore.js code | Notices inside the file |
| `rapier/bindings/c/testbed` | raylib, GLFW, GLAD and others | [Its notices](engine/rapier/bindings/c/testbed/THIRD_PARTY_NOTICES.txt) and `licenses/` |
| `wasmtime/crates/c-api/include/wasm.h` | [WebAssembly/wasm-c-api](https://github.com/WebAssembly/wasm-c-api) | [Apache-2.0](LICENSES/third-party/adapted/wasm-c-api-LICENSE.txt) |
| `wasmtime/crates/wasmtime/src/runtime/vm/sys/unix/machports.rs` | Mozilla SpiderMonkey `WasmSignalHandlers.cpp` | Apache-2.0, per that file's header |
| `wasmtime/crates/wasi/src/filesystem/primitives` | Rust standard library | MIT or Apache-2.0 |
| `wasmtime/cranelift/filetests/src/test_unwind.rs` | [gimli-rs/gimli](https://github.com/gimli-rs/gimli) example | [MIT](LICENSES/third-party/adapted/gimli-LICENSE-MIT.txt) or Apache-2.0 |
| `bevy/crates/bevy_pbr/src/ssao/ssao.wesl` | Intel XeGTAO and [cdrinmatane/SSRT3](https://github.com/cdrinmatane/SSRT3) | [MIT, XeGTAO](LICENSES/third-party/adapted/xegtao-LICENSE.txt), [MIT, SSRT3](LICENSES/third-party/adapted/ssrt3-LICENSE.txt) |
| `bevy/crates/bevy_pbr/src/ssao/mod.rs`, Hilbert index | A Shadertoy page. XeGTAO carries the same function and cites the same page | [MIT, XeGTAO](LICENSES/third-party/adapted/xegtao-LICENSE.txt). The page's own terms are not confirmed |
| `bevy/crates/bevy_anti_alias/src/taa/taa.wesl` | Three functions from [playdeadgames/temporal](https://github.com/playdeadgames/temporal) | [MIT](LICENSES/third-party/adapted/playdead-temporal-LICENSE.txt) |
| `bevy/crates/bevy_core_pipeline/src/tonemapping.wesl`, ACES fit | [TheRealMJP/BakingLab](https://github.com/TheRealMJP/BakingLab), written by Stephen Hill | [MIT](LICENSES/third-party/adapted/bakinglab-LICENSE.txt) |
| `bevy/crates/bevy_anti_alias/src/fxaa/fxaa.wesl` | NVIDIA FXAA 3.11 by Timothy Lottes, through [Rendu](https://github.com/kosua20/Rendu) with changes from [Fyrox](https://github.com/FyroxEngine/Fyrox) | [MIT, Rendu](LICENSES/third-party/adapted/rendu-LICENSE.txt), [MIT, Fyrox](LICENSES/third-party/adapted/fyrox-LICENSE.md). NVIDIA's own terms are not confirmed |
| `bevy/crates/bevy_pbr/src/meshlet/cull_shared.wesl` | LOD error calculation from [zeux/meshoptimizer](https://github.com/zeux/meshoptimizer) | [MIT](LICENSES/third-party/adapted/meshoptimizer-LICENSE.md) |
| `bevy/crates/bevy_pbr/src/meshlet/visibility_buffer_resolve.wesl` | Partial derivatives from [ConfettiFX/The-Forge](https://github.com/ConfettiFX/The-Forge) | [Apache-2.0](LICENSES/third-party/adapted/the-forge-LICENSE.txt) |
| `bevy/crates/bevy_core_pipeline/src/oit/resolve/oit_resolve.wesl` | [KhronosGroup/Vulkan-Samples](https://github.com/KhronosGroup/Vulkan-Samples), Google | [Apache-2.0](LICENSES/third-party/adapted/vulkan-samples-LICENSE.txt) |
| `bevy/crates/bevy_pbr/src/render/pbr_lighting.wesl`, light attenuation and BRDF terms | [google/filament](https://github.com/google/filament) | [Apache-2.0](LICENSES/third-party/adapted/filament-LICENSE.txt) |
| `bevy/crates/bevy_pbr/src/ltc/ltc.ktx2` and its use in `pbr_lighting.wesl` | [selfshadow/ltc_code](https://github.com/selfshadow/ltc_code), Heitz, Dupuy, Hill and Neubelt | [BSD-style](LICENSES/third-party/adapted/ltc-code-LICENSE.txt) |
| `bevy/crates/bevy_ui_render/src/blur.rs`, `blur.wesl` | Kernel constants from [mikepound/convolve](https://github.com/mikepound/convolve) | [Unlicense](LICENSES/third-party/adapted/convolve-LICENSE.txt) |
| `bevy/crates/bevy_color/src/okcolor_convert.rs`, cube root | `libm` | [Compiler builtins text](LICENSES/third-party/rust/compiler-builtins-LICENSE.txt) |
| `bevy/crates/bevy_tasks/src/edge_executor.rs` | [ivmarkov/edge-executor](https://github.com/ivmarkov/edge-executor) | [MIT](LICENSES/third-party/adapted/edge-executor-LICENSE-MIT.txt) or Apache-2.0 |
| `bevy/crates/bevy_camera_controller/src/pan_orbit_camera` | [aevyrie/bevy_editor_cam](https://github.com/aevyrie/bevy_editor_cam) | [MIT](LICENSES/third-party/adapted/bevy-editor-cam-LICENSE-MIT.txt) or Apache-2.0 |
| `bevy/crates/bevy_transform/src/components/global_transform.rs` | Formula from [bitshifter/glam-rs](https://github.com/bitshifter/glam-rs) | [MIT](LICENSES/third-party/adapted/glam-LICENSE-MIT.txt) or Apache-2.0 |
| `bevy/assets/shaders/sprite_material.wesl`, simplex noise | [johanhelsing/noisy_bevy](https://github.com/johanhelsing/noisy_bevy) | [MIT](LICENSES/third-party/adapted/noisy-bevy-LICENSE-MIT.txt), see [its note](LICENSES/third-party/adapted/noisy-bevy-LICENSE.txt) |
| `bevy/crates/bevy_input/src/keyboard.rs`, `bevy/crates/bevy_window/src/cursor/system_cursor.rs` | Documentation from [winit](https://github.com/rust-windowing/winit) and [cursor-icon](https://github.com/rust-windowing/cursor-icon) | [Apache-2.0](LICENSES/third-party/adapted/winit-LICENSE.txt), [MIT](LICENSES/third-party/adapted/cursor-icon-LICENSE-MIT.txt) |
| `bevy/examples/animation/custom_skinned_mesh.rs`, `examples/gltf/gltf_skinned_mesh.rs` | [KhronosGroup/glTF-Tutorials](https://github.com/KhronosGroup/glTF-Tutorials) | [CC BY 4.0](LICENSES/third-party/adapted/gltf-tutorials-LICENSE.txt) |
| `bevy/examples/app/headless_renderer.rs` | [sotrh/learn-wgpu](https://github.com/sotrh/learn-wgpu) | [MIT](LICENSES/third-party/adapted/learn-wgpu-LICENSE.md) |
| `bevy/examples/mobile/build_rust_deps.sh` | [mozilla/glean](https://github.com/mozilla/glean) build script | [MPL-2.0](LICENSES/third-party/adapted/glean-LICENSE.txt), see [open items](#open-items) |
| `rapier/examples2d/b2d_*.rs` and their C ports | Benchmarks from [erincatto/box2d](https://github.com/erincatto/box2d) | [MIT](LICENSES/third-party/adapted/box2d-LICENSE.txt) |
| `rapier/examples3d/b3d_*.rs` and their C ports | Benchmarks from [erincatto/box3d](https://github.com/erincatto/box3d) | [MIT](LICENSES/third-party/adapted/box3d-LICENSE.txt) |
| `rapier/examples2d/s2d_*.rs` and their C ports | Scenes inspired by [erincatto/solver2d](https://github.com/erincatto/solver2d) | [MIT](LICENSES/third-party/adapted/solver2d-LICENSE.txt) |
| `rapier/src/control/ray_cast_vehicle_controller.rs` | `btRaycastVehicle` from [bulletphysics/bullet3](https://github.com/bulletphysics/bullet3) | [zlib](LICENSES/third-party/adapted/bullet3-LICENSE.txt) |
| `rapier/examples3d/vehicle_joints3.rs` | [h3r2tic/cornell-mcray](https://github.com/h3r2tic/cornell-mcray) | [MIT](LICENSES/third-party/adapted/cornell-mcray-LICENSE-MIT.txt) or Apache-2.0 |
| `rapier/bindings/bevy_rapier/bevy_rapier_benches3d/benches/cubes.rs` | [Jondolf/avian](https://github.com/Jondolf/avian) benchmark | [MIT](LICENSES/third-party/adapted/avian-LICENSE-MIT.txt) or Apache-2.0 |
| `wasmtime/cranelift/codegen/src/isa/aarch64/inst/imms.rs` | Port from [VIXL](https://github.com/Linaro/vixl) | [BSD-3-Clause](LICENSES/third-party/adapted/vixl-LICENCE.txt) |
| `wasmtime/cranelift/codegen/src/isa/x64/lower.isle`, one conversion sequence | LLVM | [Apache-2.0 WITH LLVM-exception](LICENSES/third-party/llvm-compiler-rt-LICENSE.txt) |
| `wasmtime/cranelift/control/src/chaos.rs` | Documentation example of [rust-fuzz/arbitrary](https://github.com/rust-fuzz/arbitrary) | [MIT](LICENSES/third-party/adapted/arbitrary-LICENSE-MIT.txt) or Apache-2.0 |
| `wasmtime/crates/fuzzing/src/generators/single_inst_module.rs` | `wasm-smith`, [bytecodealliance/wasm-tools](https://github.com/bytecodealliance/wasm-tools) | [MIT](LICENSES/third-party/adapted/wasm-tools-LICENSE-MIT.txt) or Apache-2.0 |
| `wasmtime/crates/wasmtime/src/runtime/vm/parking_spot.rs` | A simplified version of `parking_lot_core` from [Amanieu/parking_lot](https://github.com/Amanieu/parking_lot) | [MIT](LICENSES/third-party/adapted/parking-lot-LICENSE-MIT.txt) or Apache-2.0 |
| `wasmtime/crates/wasi/witx/p0` | Content derived from [NuxiNL/cloudabi](https://github.com/NuxiNL/cloudabi) | [BSD-2-Clause](LICENSES/third-party/adapted/cloudabi-LICENSE.txt) |
| `wasmtime/examples/memory.c`, `multi.c` | Examples from [WebAssembly/wasm-c-api](https://github.com/WebAssembly/wasm-c-api) | [Apache-2.0](LICENSES/third-party/adapted/wasm-c-api-LICENSE.txt) |
| `rapier/src/data/graph.rs`, `bevy/crates/bevy_ecs/src/schedule/graph/graph_map.rs`, `tarjan_scc.rs` | [petgraph/petgraph](https://github.com/petgraph/petgraph) | [MIT or Apache-2.0, petgraph in the Rust texts](LICENSES/third-party/rust-crates.txt) |

#### Terms not confirmed

| Path under `engine/` | Origin | What was checked |
| --- | --- | --- |
| `bevy/crates/bevy_core_pipeline/src/tonemapping/luts/AgX-default_contrast.ktx2` | [MrLixm/AgXc](https://github.com/MrLixm/AgXc) `898198e0` | No license file at that revision and no license named in its readme |
| `bevy/crates/bevy_core_pipeline/src/tonemapping/luts/Blender_-11_12.ktx2` | Exported from Blender's Filmic transform, see `info.txt` | No license stated for the exported table |
| `wasmtime/src/commands/serve.rs`, socket inheritance | The comment says the logic is from systemd's `sd-daemon.c`, which is `LGPL-2.1-or-later` (commit `7a26ac1a`) | The Rust code follows the same environment variable protocol. Whether it is a derived work is not determined |
| `bevy/crates/bevy_mesh/src/primitives/dim3/capsule.rs`, `torus.rs` | Two blog posts linked there | No license looked up or stated in the source |
| `bevy/crates/bevy_pbr/src/render/parallax_mapping.wesl` | An archived tutorial linked there | No license stated in the source |
| `wasmtime/cranelift/isle/veri/veri/src/encoded/clz.rs`, `cls.rs` | A Stack Overflow answer | Stack Overflow content is CC BY-SA, version not confirmed |
| `wasmtime/crates/explorer/src/index.js`, CRC | Wikipedia | Wikipedia text is CC BY-SA, whether this covers the code is not determined |
| `bevy/crates/bevy_core_pipeline/src/tonemapping.wesl`, colour grading | Blender's compositor | The comment says the formulas are taken from it. Blender is GPL-licensed. Whether formulas alone carry that is not determined |
| `bevy/crates/bevy_core_pipeline/src/tonemapping.wesl`, dithering and AgX | A Valve GDC 2015 slide, and AgX | No license stated |
| `bevy/crates/bevy_anti_alias/src/taa/taa.wesl`, Catmull-Rom filter | A gist by TheRealMJP | No license stated in the source |
| `bevy/crates/bevy_pbr/src/atmosphere/mod.rs` | A Shadertoy page and sebh/UnrealEngineSkyAtmosphere, named as reference implementations | Whether code came from them is not determined |
| `bevy/crates/bevy_pbr/src/render/pbr_lighting.wesl`, `light_probe/environment_filter.wesl`, `generate.rs` | Fits and listings from talks, blogs and an AMD paper | No license looked up |
| `bevy/crates/bevy_pbr/src/render/pbr_fragment.wesl`, `shadow_sampling.wesl`, `utils.wesl` | Blog posts, a PCG hash and Ray Tracing Gems | No license looked up |
| `bevy/crates/bevy_post_process/src/bloom/bloom.wesl`, `effect_stack/chromatic_aberration.rs` | A blog post and the *Inside* GDC talk | No license looked up |
| `bevy/crates/bevy_gizmos_render/src/lines.wesl`, `bevy_light/src/cluster/assign.rs`, `bevy_pbr/src/cluster/cluster_raster.wesl` | Two blog posts | No license looked up |
| `bevy/crates/bevy_ui_render/src/blur.rs`, `blur.wesl` | Parameters from a blog post | No license looked up |
| `bevy/crates/bevy_color/src/okhwba.rs` | An article by Björn Ottosson | No license looked up for the article |
| `bevy/crates/bevy_pbr/src/deferred/types.wesl`, `bevy_solari/src/scene/ray_cone.wesl`, `realtime/world_cache_query.wesl` | Journal papers and a blog | No license looked up |
| `bevy/crates/bevy_input/src/gamepad.rs`, `rapier/src/utils/copysign.rs` | Stack Overflow answers | Stack Overflow content is CC BY-SA, whether these lines are covered is not determined |
| `rapier/src/utils/orthonormal_basis.rs` | A Pixar paper | No license looked up |
| `bevy/examples/large_scenes/caldera_hotel/src/main.rs` | A hash function from a blog | No license looked up |
| `wasmtime/cranelift/codegen/src/isa/aarch64/spec/primitives.isle` | Arm architecture pseudocode | No license looked up |
| `wasmtime/winch/codegen/src/isa/x64/masm.rs` | A SpiderMonkey instruction sequence is cited | Whether code was copied is not determined |
| `wasmtime/crates/*/wit/deps` | WASI interface definitions vendored from WebAssembly repositories | No license file looked up |
| `bevy/crates/bevy_pbr/src/render/fog.wesl`, fog formulas | "Fog formulas adapted from" Microsoft documentation, a catlikecoding tutorial and an iquilezles.org article | No license looked up |

[Bevy's credits](engine/bevy/CREDITS.md) also name `hecs`, `legion_transform`,
the `wgpu-rs` examples and `yaks` as adapted code.

### Fonts

| Path under `engine/` | Font | License text |
| --- | --- | --- |
| `bevy/assets/fonts/EBGaramond12-Regular.otf` | EB Garamond, Georg Duffner | OFL 1.1, `EBGaramond-LICENSE` beside it |
| `bevy/assets/fonts/FiraMono-Medium.ttf` and the copy in `bevy/crates/bevy_feathers/src/assets/fonts` | Fira Mono, Mozilla and Telefonica | OFL 1.1, `FiraMono-LICENSE` beside each |
| `bevy/crates/bevy_text/src/FiraMono-subset.ttf` | Fira Mono subset | OFL 1.1, `bevy/assets/fonts/FiraMono-LICENSE` |
| `bevy/assets/fonts/MonaSans-VariableFont.ttf` | Mona Sans Project Authors | OFL 1.1, `OFL.txt` beside it |
| `bevy/assets/fonts/FiraSans-Bold.ttf`, `rapier/assets/FiraSans-Bold.ttf`, `rapier/bindings/bevy_rapier/assets/FiraSans-Bold.ttf` | Fira Sans | OFL 1.1, as in `rapier/bindings/c/testbed/licenses/FiraSans-LICENSE.txt` |
| `bevy/crates/bevy_feathers/src/assets/fonts/Firava*.ttf` | Firava, from Fira by Mozilla and Telefonica | OFL 1.1, `Firava-License.txt` |
| `bevy/crates/bevy_feathers/src/assets/fonts/KeySymbols.ttf` | DejaVu derivative with Bitstream Vera and Arev glyphs | `KeySymbols-LICENSE.txt` |
| `bevy/crates/bevy_feathers/src/assets/fonts/NotoSansSymbols2-U+1F7D5.ttf` | Noto Project Authors | OFL 1.1, `NotoSansSymbols2-LICENSE.txt` |
| `bevy_replicon/example_backend/assets/NotoEmoji-Regular.ttf` | Noto Emoji | OFL 1.1, `LICENSE` beside it |
| `rapier/src_testbed/Inconsolata.otf` | Inconsolata | OFL 1.1, stated inside the font file, Copyright 2006 Raph Levien |

### Other engine assets

| Path under `engine/` | Origin and license |
| --- | --- |
| `bevy/assets` items listed in [Bevy's credits](engine/bevy/CREDITS.md) | As listed there: CC0, CC BY 4.0, OFL 1.1 and MIT OR Apache-2.0. Keep the named attributions. |
| `bevy/assets/models/AnisotropyBarnLamp` | (c) 2023 Wayfair, model and textures by Eric Chadwick, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), as its `.gltf` states and [Khronos](https://github.com/KhronosGroup/glTF-Sample-Assets/tree/6927e3f720516e33929f0361d564a2c075f4b3d2/Models/AnisotropyBarnLamp) confirms |
| `bevy/assets/cursors/kenney_crosshairPack`, `textures/fantasy_ui_borders`, `textures/simplespace` | Kenney, CC0, `License.txt` in each |
| `bevy/assets/textures/Ryfjallet_cubemap*` | Emil Persson (Humus), [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/), modified, see the readme beside it |
| `bevy/assets/environment_maps/pisa_*` | Converted from Khronos glTF-Sample-Environments, see `info.txt`. No license stated there. |
| `bevy/crates/bevy_inspector/src/assets/icons` | See `CREDITS.md` there |
| `rapier/assets/3d/T12` | [gkjohnson/urdf-loaders](https://github.com/gkjohnson/urdf-loaders), Apache-2.0 |
| `rapier/website/static/demos2d`, `demos3d` | Built demos. JavaScript notices are in the `index.js.LICENSE.txt` files. |
| `rapier/website/static/physx.release.wasm`, `ammo.wasm.wasm`, `Box2D_v2.3.1_min.wasm.wasm` | Compiled PhysX, Bullet (ammo.js) and Box2D. No license text beside them, see [open items](#open-items). |

## Steamworks SDK

The Steamworks SDK is proprietary software of Valve Corporation. It is not in
this repository and no WRECKSHOP license covers it. The optional `steam`
feature fetches the `steamworks-sys` crate, which carries Valve's headers and
redistributable libraries. Using or shipping them is subject to Valve's
[Steamworks SDK terms](https://partner.steamgames.com/documentation/sdk_access_agreement).
The `MIT / Apache-2.0` label of that crate covers its Rust code only.

## Guest toolchains and runtimes

The Windows setup task uses the pins in
[packages.json](tools/pipeline/backends/windows/packages.json) and
[rust.json](tools/pipeline/backends/windows/rust.json). None of the compilers is stored in this repository. Built
guest modules are not stored either. Whoever distributes a built guest
distributes the code in the third column and must include its license.

| Guest | Built with | Code that ends up inside the module | License of that code | Text |
| --- | --- | --- | --- | --- |
| Luau | WASI SDK 35.0, Luau 0.751 | Luau VM, WASI libc, libc++, compiler runtime | MIT (Roblox, Lua.org), plus the [WASI SDK licenses](#wasi-sdk-and-c3-license-texts) | [Luau](LICENSES/third-party/luau-LICENSE.txt), [Lua](LICENSES/third-party/luau-lua-LICENSE.txt) |
| C# | .NET 11 Mono WASI 11.0.1, WASI SDK 35.0 | Mono runtime, framework assemblies, zlib, zstd, WASI libc, libc++ | MIT and the notices in the .NET file | [.NET](LICENSES/third-party/dotnet-mono-LICENSE.txt), [.NET third party](LICENSES/third-party/dotnet-mono-THIRD-PARTY-NOTICES.txt) |
| C, C++ | WASI SDK 35.0, freestanding | No library. Compiler runtime only if the compiler emits a call to it | Apache-2.0 WITH LLVM-exception | [compiler-rt](LICENSES/third-party/llvm-compiler-rt-LICENSE.txt) |
| Rust | Rust 1.101.0 | `core`, `alloc`, `std` and compiler builtins as used | MIT OR Apache-2.0 | [Standard library notices](LICENSES/third-party/rust/COPYRIGHT-library.html), [copyright](LICENSES/third-party/rust/COPYRIGHT.txt), [MIT](LICENSES/third-party/rust/LICENSE-MIT.txt), [Apache-2.0](LICENSES/third-party/rust/LICENSE-APACHE.txt), [compiler builtins](LICENSES/third-party/rust/compiler-builtins-LICENSE.txt) |
| Zig | Zig 0.17.1 | Zig standard library and compiler runtime as used | MIT | [Zig](LICENSES/third-party/zig-LICENSE.txt) |
| Odin | Odin dev-2026-12a | Odin base and runtime packages, compiler-rt builtins as used | zlib. compiler-rt is Apache-2.0 WITH LLVM-exception | [Odin](LICENSES/third-party/odin-LICENSE.txt), [compiler-rt](LICENSES/third-party/odin-compiler-rt-LICENSE.txt) |
| C3 | c3c 0.8.7, standard library off | Compiler builtins as used | MIT. The compiler itself is LGPL-3.0 and is a tool only | [C3](LICENSES/third-party/c3-LICENSE.txt), [compiler](LICENSES/third-party/c3-LICENSE_SRC.txt) |
| AssemblyScript | asc 0.28.21 | AssemblyScript standard library and stub runtime | Apache-2.0 | [License](LICENSES/third-party/assemblyscript-LICENSE.txt), [Notice](LICENSES/third-party/assemblyscript-NOTICE.txt) |

### WASI SDK and C3 license texts

The WASI SDK and C3 downloads carry no license files. These are copied from the
official repositories at the pinned versions: wasi-sdk-35, wasi-libc
`1b72a152edb3`, LLVM `5b10d2d74929` (23.1.6) and c3c v0.8.7. The hash is SHA-256
of the downloaded file.

| Text | Source | SHA-256 |
| --- | --- | --- |
| [wasi-sdk-LICENSE.txt](LICENSES/third-party/wasi-sdk-LICENSE.txt) | https://raw.githubusercontent.com/WebAssembly/wasi-sdk/cd0673eeb91c404ee808e4215dbc157ee9a5cca4/LICENSE | `268872b9816f90fd8e85db5a28d33f8150ebb8dd016653fb39ef1f94f2686bc5` |
| [wasi-libc-LICENSE.txt](LICENSES/third-party/wasi-libc-LICENSE.txt) | https://raw.githubusercontent.com/WebAssembly/wasi-libc/1b72a152edb329d7b8400d03d5db85ede3dd13ac/LICENSE | `2711a8b5a5cdfef0e639f96c1aca12ae23d7d64a02d0507f1bdf14d2b27bbc3a` |
| [wasi-libc-LICENSE-APACHE.txt](LICENSES/third-party/wasi-libc-LICENSE-APACHE.txt) | https://raw.githubusercontent.com/WebAssembly/wasi-libc/1b72a152edb329d7b8400d03d5db85ede3dd13ac/LICENSE-APACHE | `a60eea817514531668d7e00765731449fe14d059d3249e0bc93b36de45f759f2` |
| [wasi-libc-LICENSE-APACHE-LLVM.txt](LICENSES/third-party/wasi-libc-LICENSE-APACHE-LLVM.txt) | https://raw.githubusercontent.com/WebAssembly/wasi-libc/1b72a152edb329d7b8400d03d5db85ede3dd13ac/LICENSE-APACHE-LLVM | `268872b9816f90fd8e85db5a28d33f8150ebb8dd016653fb39ef1f94f2686bc5` |
| [wasi-libc-LICENSE-MIT.txt](LICENSES/third-party/wasi-libc-LICENSE-MIT.txt) | https://raw.githubusercontent.com/WebAssembly/wasi-libc/1b72a152edb329d7b8400d03d5db85ede3dd13ac/LICENSE-MIT | `23f18e03dc49df91622fe2a76176497404e46ced8a715d9d2b67a7446571cca3` |
| [wasi-libc-cloudlibc-LICENSE.txt](LICENSES/third-party/wasi-libc-cloudlibc-LICENSE.txt) | https://raw.githubusercontent.com/WebAssembly/wasi-libc/1b72a152edb329d7b8400d03d5db85ede3dd13ac/libc-bottom-half/cloudlibc/LICENSE | `c8b789cf5a746611e6300a0cc7750dbf92b61912a709d04e639245f7290656d0` |
| [wasi-libc-musl-COPYRIGHT.txt](LICENSES/third-party/wasi-libc-musl-COPYRIGHT.txt) | https://raw.githubusercontent.com/WebAssembly/wasi-libc/1b72a152edb329d7b8400d03d5db85ede3dd13ac/libc-top-half/musl/COPYRIGHT | `b870108ec5e7790e9f9919064f1b9421d62d5f9b0e6c230c6adf7ea2da62e97b` |
| [wasi-libc-musl-fts-COPYING.txt](LICENSES/third-party/wasi-libc-musl-fts-COPYING.txt) | https://raw.githubusercontent.com/WebAssembly/wasi-libc/1b72a152edb329d7b8400d03d5db85ede3dd13ac/fts/musl-fts/COPYING | `55af87e4017668f54467a3380e7ebbac5e672d8c763bfe95e6fc882a6fdc4046` |
| [llvm-libcxx-LICENSE.txt](LICENSES/third-party/llvm-libcxx-LICENSE.txt) | https://raw.githubusercontent.com/llvm/llvm-project/5b10d2d74929eae78912771222c9855af97496f4/libcxx/LICENSE.TXT | `539dd7aed86e8a4f12cbdd0e6c50c189c7d74847e4fecc64ce2c6ee3a01da38b` |
| [llvm-libcxxabi-LICENSE.txt](LICENSES/third-party/llvm-libcxxabi-LICENSE.txt) | https://raw.githubusercontent.com/llvm/llvm-project/5b10d2d74929eae78912771222c9855af97496f4/libcxxabi/LICENSE.TXT | `e2b35be49f7284a45b7baca8fc7b3ab7440e7902392b2528a457816b5bb2a15c` |
| [llvm-compiler-rt-LICENSE.txt](LICENSES/third-party/llvm-compiler-rt-LICENSE.txt) | https://raw.githubusercontent.com/llvm/llvm-project/5b10d2d74929eae78912771222c9855af97496f4/compiler-rt/LICENSE.TXT | `1a8f1058753f1ba890de984e48f0242a3a5c29a6a8f2ed9fd813f36985387e8d` |
| [llvm-libunwind-LICENSE.txt](LICENSES/third-party/llvm-libunwind-LICENSE.txt) | https://raw.githubusercontent.com/llvm/llvm-project/5b10d2d74929eae78912771222c9855af97496f4/libunwind/LICENSE.TXT | `b5efebcaca80879234098e52d1725e6d9eb8fb96a19fce625d39184b705f7b6d` |
| [c3-LICENSE.txt](LICENSES/third-party/c3-LICENSE.txt) | https://raw.githubusercontent.com/c3lang/c3c/90de6bbabdd68f80fc3f558fdfae95faec69ca88/LICENSE | `0a1de2181f8b6cc3c02c1281b04785080fd467941fddb2d18505c6b834e09155` |
| [c3-LICENSE_SRC.txt](LICENSES/third-party/c3-LICENSE_SRC.txt) | https://raw.githubusercontent.com/c3lang/c3c/90de6bbabdd68f80fc3f558fdfae95faec69ca88/LICENSE_SRC | `e3a994d82e644b03a792a930f574002658412f62407f5fee083f2555c5f23118` |

WASI libc is offered under Apache-2.0 WITH LLVM-exception, Apache-2.0 or MIT,
with parts under BSD-2-Clause (cloudlibc), MIT (musl, emmalloc), BSD-3-Clause
(musl-fts) and CC0 (dlmalloc). libc++, libc++abi, libunwind and compiler-rt are
in the LLVM files.

Tools only, with no code of theirs in a guest or a host: Xmake 3.1.3, Node.js
26.15.1, Binaryen 131 and long 5.3.2 (used by `asc`),
`luau-compile` 0.751, the .NET SDK 11.0.101 and its WebAssembly build tasks,
rustfmt and Cargo. On Windows the LLVM Rust target links MinGW-w64 runtime
objects, LLVM's libunwind and Zig's C runtime into the host programs.

### Adapted code and Rust license texts

Copied from the official repositories. The Rust files are from the commit of
the pinned toolchain, `4fe83d837d4f`. `COPYRIGHT-library.html` and the Odin
compiler-rt text are copied from the pinned toolchain downloads. The hash is
SHA-256 of the downloaded file. The ring and Ottosson texts keep only the
license comment at the top of the source file.

| Text | Source | SHA-256 |
| --- | --- | --- |
| [fidelityfx-c16b1d28-LICENSE.txt](LICENSES/third-party/adapted/fidelityfx-c16b1d28-LICENSE.txt) | https://raw.githubusercontent.com/GPUOpen-LibrariesAndSDKs/FidelityFX-SDK/c16b1d286b5b438b75da159ab51ff426bacea3d1/sdk/LICENSE.txt | `82cf74fc23885107c7f69249ac3f1dac55898ff68320eb2c753984cae6b2d78a` |
| [fidelityfx-d7531ae4-LICENSE.txt](LICENSES/third-party/adapted/fidelityfx-d7531ae4-LICENSE.txt) | https://raw.githubusercontent.com/GPUOpen-LibrariesAndSDKs/FidelityFX-SDK/d7531ae47d8b36a5d4025663e731a47a38be882f/LICENSE.txt | `5181f1d14a6319dd5661dc032c381a7354513412b690d0692fb612417608a208` |
| [radiance-LICENSE.txt](LICENSES/third-party/adapted/radiance-LICENSE.txt) | https://raw.githubusercontent.com/SparkyPotato/radiance/4aa17a3a5be7a0466dc69713e249bbcee9f46057/LICENSE.txt | `fd80a26fbb3f644af1fa994134446702932968519797227e07a1368dea80f0bc` |
| [wgpu-profiler-LICENSE-APACHE.txt](LICENSES/third-party/adapted/wgpu-profiler-LICENSE-APACHE.txt) | https://raw.githubusercontent.com/Wumpf/wgpu-profiler/f9de342a62cb75f50904a98d11dd2bbeb40ceab8/LICENSE-APACHE | `6b0f8da5c56c802d07761312c5e51b1d6ee6860e2fddca629372e9b4d257e21f` |
| [wgpu-profiler-LICENSE-MIT.txt](LICENSES/third-party/adapted/wgpu-profiler-LICENSE-MIT.txt) | https://raw.githubusercontent.com/Wumpf/wgpu-profiler/f9de342a62cb75f50904a98d11dd2bbeb40ceab8/LICENSE-MIT | `c00f24c69536b0c4c736a1d51b480f8c60ea49c7db92eba54f88a698e44a7321` |
| [tony-mc-mapface-LICENSE-MIT.txt](LICENSES/third-party/adapted/tony-mc-mapface-LICENSE-MIT.txt) | https://raw.githubusercontent.com/h3r2tic/tony-mc-mapface/909e51c8a74251fd828770248476cb084081e08c/LICENSE-MIT | `b00743beb398b2dac3fbc451e780b9f4cb0e9bdc04a27ff448e919b3bf1dc32a` |
| [dirs-sys-LICENSE-MIT.txt](LICENSES/third-party/adapted/dirs-sys-LICENSE-MIT.txt) | https://raw.githubusercontent.com/dirs-dev/dirs-sys-rs/8bcd4aa2c35990d57a2cff2953793525fc42709c/LICENSE-MIT | `6a2e0ade09a7d5f816f11566fee2b151b32235a7fad52b41d49cce96f833c1a9` |
| [khronos-tonemapping-LICENSE.md](LICENSES/third-party/adapted/khronos-tonemapping-LICENSE.md) | https://raw.githubusercontent.com/KhronosGroup/ToneMapping/180b1a7bddec33f73fe41712a2963cc3ad8e5547/LICENSE.md | `c71d239df91726fc519c6eb72d318ec65820627232b2f796219e87dcf35d0ab4` |
| [gltf-sample-renderer-LICENSE.md](LICENSES/third-party/adapted/gltf-sample-renderer-LICENSE.md) | https://raw.githubusercontent.com/KhronosGroup/glTF-Sample-Renderer/bec106e53da4a6a398aa3205f0f96563519a657e/LICENSE.md | `cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30` |
| [wasm-c-api-LICENSE.txt](LICENSES/third-party/adapted/wasm-c-api-LICENSE.txt) | https://raw.githubusercontent.com/WebAssembly/wasm-c-api/9d6b93764ac96cdd9db51081c363e09d2d488b4d/LICENSE | `c6596eb7be8581c18be736c846fb9173b69eccf6ef94c5135893ec56bd92ba08` |
| [generational-arena-LICENSE.txt](LICENSES/third-party/adapted/generational-arena-LICENSE.txt) | https://raw.githubusercontent.com/fitzgen/generational-arena/6dbc29e573aa192a2c7ae9c7f968eb8853311294/LICENSE | `1f256ecad192880510e84ad60474eab7589218784b9a50bc7ceee34c2b91f1d5` |
| [gimli-LICENSE-MIT.txt](LICENSES/third-party/adapted/gimli-LICENSE-MIT.txt) | https://raw.githubusercontent.com/gimli-rs/gimli/1e49ffc9af4ec64a1b7316924d73c933dd7157c5/LICENSE-MIT | `7b63ecd5f1902af1b63729947373683c32745c16a10e8e6292e2e2dcd7e90ae0` |
| [docusaurus-LICENSE.txt](LICENSES/third-party/adapted/docusaurus-LICENSE.txt) | https://raw.githubusercontent.com/facebook/docusaurus/a6c9d9316f02af063c25d68faa5e2ef0789d12ba/LICENSE | `52412d7bc7ce4157ea628bbaacb8829e0a9cb3c58f57f99176126bc8cf2bfc85` |
| [ring-test-rs.txt](LICENSES/third-party/adapted/ring-test-rs.txt) | https://raw.githubusercontent.com/briansmith/ring/befdc87ac7cbca615ab5d68724f4355434d3a620/src/test.rs | `4b45e70bda7583df18522dc44ff89dc34b4e551b0ad870bafa70e6a6e200de43` |
| [bottosson-ok_color-h.txt](LICENSES/third-party/adapted/bottosson-ok_color-h.txt) | https://raw.githubusercontent.com/bottosson/bottosson.github.io/master/misc/ok_color.h | `c4177a8c7b9363e83c7cc1125c0d6979f78c9c666f28c0860487528d15637125` |
| [COPYRIGHT.txt](LICENSES/third-party/rust/COPYRIGHT.txt) | https://raw.githubusercontent.com/rust-lang/rust/4fe83d837d4fb63f0c49e9bf5c74ea07cb8ced25/COPYRIGHT | `172020dbfd5b53a226dfde77616190a48dcff519b0bc0e6deb91a8450782c4af` |
| [LICENSE-MIT.txt](LICENSES/third-party/rust/LICENSE-MIT.txt) | https://raw.githubusercontent.com/rust-lang/rust/4fe83d837d4fb63f0c49e9bf5c74ea07cb8ced25/LICENSE-MIT | `b71bd43a069ca0641a9ecfe585ca7b3c53b5cc1608f8b68321168698e28b5ea1` |
| [LICENSE-APACHE.txt](LICENSES/third-party/rust/LICENSE-APACHE.txt) | https://raw.githubusercontent.com/rust-lang/rust/4fe83d837d4fb63f0c49e9bf5c74ea07cb8ced25/LICENSE-APACHE | `62c7a1e35f56406896d7aa7ca52d0cc0d272ac022b5d2796e7d6905db8a3636a` |
| [compiler-builtins-LICENSE.txt](LICENSES/third-party/rust/compiler-builtins-LICENSE.txt) | https://raw.githubusercontent.com/rust-lang/rust/4fe83d837d4fb63f0c49e9bf5c74ea07cb8ced25/library/compiler-builtins/LICENSE.txt | `ab6eec6caf0fa5775e411c7a8bc6a45c4ef2956b0980b157ab74fc5cd62a928b` |
| [xegtao-LICENSE.txt](LICENSES/third-party/adapted/xegtao-LICENSE.txt) | https://raw.githubusercontent.com/GameTechDev/XeGTAO/0d177ce06bfa642f64d8af4de1197ad1bcb862d4/LICENSE | `1f3bfd6b628535f0f0e779e70c260cfdc1bb45bc8644d7108e65f83e24a05cba` |
| [ssrt3-LICENSE.txt](LICENSES/third-party/adapted/ssrt3-LICENSE.txt) | https://raw.githubusercontent.com/cdrinmatane/SSRT3/b38d82140acf646ee485f9ab16a5fa84906f2231/LICENSE | `87f3f863d2637c5dd769a860ce0c53ff8029e63cd31a6259cf9493d32f7716c5` |
| [playdead-temporal-LICENSE.txt](LICENSES/third-party/adapted/playdead-temporal-LICENSE.txt) | https://raw.githubusercontent.com/playdeadgames/temporal/4795aa0007d464371abe60b7b28a1cf893a4e349/LICENSE.txt | `195e45a4125ef86ed9363924fe5804a16e1193f06d8c9bda801470dd7e720aa2` |
| [bakinglab-LICENSE.txt](LICENSES/third-party/adapted/bakinglab-LICENSE.txt) | https://raw.githubusercontent.com/TheRealMJP/BakingLab/c3868af50d72afc13cdfe513a1e0c6a4fafdac8c/LICENSE | `751878625007bd944c6f0b8b43e1bbdf47da639975d49c358832043a31f1f3e8` |
| [rendu-LICENSE.txt](LICENSES/third-party/adapted/rendu-LICENSE.txt) | https://raw.githubusercontent.com/kosua20/Rendu/31dfb8a1ea9ecdfa6a6945bb0371c29ed6a8a317/LICENSE | `74b77f8114a204e1b8702f1aeef83985f6738c30fd24e6f25d7d54d4b7501d3f` |
| [fyrox-LICENSE.md](LICENSES/third-party/adapted/fyrox-LICENSE.md) | https://raw.githubusercontent.com/FyroxEngine/Fyrox/8f81f8943334cd3f65160536963ac9a8bb4cd5f5/LICENSE.md | `f3fe8ba7f8ef5a1d119ce63c77f68a0b7dec2dd5a8511e5541522212d31ec7b8` |
| [box2d-LICENSE.txt](LICENSES/third-party/adapted/box2d-LICENSE.txt) | https://raw.githubusercontent.com/erincatto/box2d/1b7aa84014e40caeb90cd80523d08f1473a2ebbc/LICENSE | `68a3e676d7e94093b102d5cba0d4e04af812040d6f230c3db67a6664574e43d2` |
| [box3d-LICENSE.txt](LICENSES/third-party/adapted/box3d-LICENSE.txt) | https://raw.githubusercontent.com/erincatto/box3d/804557eb957ae77454c33f09b34a23bd4ffb0708/LICENSE | `da5e31a26bf3cfd5ba5c96d6823e480128c81e76c107ef9d3ee5d94789184b90` |
| [solver2d-LICENSE.txt](LICENSES/third-party/adapted/solver2d-LICENSE.txt) | https://raw.githubusercontent.com/erincatto/solver2d/1e0492d81f68c7831cfa549699dd98bcb8454060/LICENSE | `ed035bb61fa9d2595b5ec3e2e49638922b23894226d53f6b1631c96ecaaa7dc9` |
| [meshoptimizer-LICENSE.md](LICENSES/third-party/adapted/meshoptimizer-LICENSE.md) | https://raw.githubusercontent.com/zeux/meshoptimizer/1e48e96c7e8059321de492865165e9ef071bffba/LICENSE.md | `d1bc307ff896c7fc65e3ff4823cc478194f7a5bc6436f99534ebede4d9e2017a` |
| [the-forge-LICENSE.txt](LICENSES/third-party/adapted/the-forge-LICENSE.txt) | https://raw.githubusercontent.com/ConfettiFX/The-Forge/9d43e69141a9cd0ce2ce2d2db5122234d3a2d5b5/LICENSE | `08aeea51934479cb3f65e382f950a312d935ba5848bc930032c619aea2c8b82e` |
| [vulkan-samples-LICENSE.txt](LICENSES/third-party/adapted/vulkan-samples-LICENSE.txt) | https://raw.githubusercontent.com/KhronosGroup/Vulkan-Samples/6a38c1d909a233a2a5ac26f57e6235d1733aa42c/LICENSE | `9c18288ad9997b4b8d62a544e01d960d3effa28e45e8cfcea6e0cacb9db33f6b` |
| [bullet3-LICENSE.txt](LICENSES/third-party/adapted/bullet3-LICENSE.txt) | https://raw.githubusercontent.com/bulletphysics/bullet3/d3afe76132fc76b0f9b2359cbaef47a3766e7fbb/LICENSE.txt | `885cd516a8420acb7c3e0b1a7119913b686495001ae564e3229740460e8cff59` |
| [bevy-editor-cam-LICENSE-MIT.txt](LICENSES/third-party/adapted/bevy-editor-cam-LICENSE-MIT.txt) | https://raw.githubusercontent.com/aevyrie/bevy_editor_cam/03dd4d81074efdace5661d12510145483327021a/LICENSE-MIT | `32a2b4a441ead9242eb288c9aefbd09ef9b5cbe6ea5d9d4a2cdd4c6e7af5527c` |
| [edge-executor-LICENSE-MIT.txt](LICENSES/third-party/adapted/edge-executor-LICENSE-MIT.txt) | https://raw.githubusercontent.com/ivmarkov/edge-executor/459b7aac4dc627bd1bbc17954c1db55e6a18cf60/LICENSE-MIT | `14864e5895b700a5018f14bb54c33b15a043f2ff55c7279599aed55275e7210e` |
| [vixl-LICENCE.txt](LICENSES/third-party/adapted/vixl-LICENCE.txt) | https://raw.githubusercontent.com/Linaro/vixl/59921852720418d0c27d443167af0df387f78f4e/LICENCE | `11752b98d1c8e77c774fe092219e7faa0865bb77bdb741b71b123b26fc896ea5` |
| [noisy-bevy-LICENSE.txt](LICENSES/third-party/adapted/noisy-bevy-LICENSE.txt) | https://raw.githubusercontent.com/johanhelsing/noisy_bevy/0bb1c1b3cf32fcf15b9bed1f911b8b25555dcf39/LICENSE | `6a35b6d3348a8ccfe66101ab138d32f7ec1e6d7a1289ab5f9510aadf55a4950c` |
| [noisy-bevy-LICENSE-MIT.txt](LICENSES/third-party/adapted/noisy-bevy-LICENSE-MIT.txt) | https://raw.githubusercontent.com/johanhelsing/noisy_bevy/0bb1c1b3cf32fcf15b9bed1f911b8b25555dcf39/LICENSE-MIT | `81a57b36af317ca61c7c70f94231027823e548fb77370d9a274c2756c1b6cdf8` |
| [glean-LICENSE.txt](LICENSES/third-party/adapted/glean-LICENSE.txt) | https://raw.githubusercontent.com/mozilla/glean/5be320cc640cfd438166f6b72bdacc6e4346dd13/LICENSE | `1f256ecad192880510e84ad60474eab7589218784b9a50bc7ceee34c2b91f1d5` |
| [cloudabi-LICENSE.txt](LICENSES/third-party/adapted/cloudabi-LICENSE.txt) | https://raw.githubusercontent.com/NuxiNL/cloudabi/b3609d5686bbc04655e57fc3913fd2f14a77d41a/LICENSE | `71e228325c4ffa0fa1ddeee7575b3498fe5f7c9e7bad994b0aeeda01e1585422` |
| [winit-LICENSE.txt](LICENSES/third-party/adapted/winit-LICENSE.txt) | https://raw.githubusercontent.com/rust-windowing/winit/367310141f04c062d6771d6b5c28f0b8b2f7631c/LICENSE | `6dc0e068dcf3a5bc8e054205b85b7720e1d49265bbc64bf515d2cf79197df69a` |
| [cursor-icon-LICENSE-MIT.txt](LICENSES/third-party/adapted/cursor-icon-LICENSE-MIT.txt) | https://raw.githubusercontent.com/rust-windowing/cursor-icon/5f76b2c1d99a4c3e16967c180219054edbe881b3/LICENSE-MIT | `c138726a726ac37bae09d0f8a48e74e8e3aa8a8952fcd10fae0fb224cc1c05f1` |
| [cornell-mcray-LICENSE-MIT.txt](LICENSES/third-party/adapted/cornell-mcray-LICENSE-MIT.txt) | https://raw.githubusercontent.com/h3r2tic/cornell-mcray/daebdc40f9762688c48f9408adcb3c31a33472b3/LICENSE-MIT | `0cd33b76edd1dd8dbe5de9d8db707bb55ccb80e4187163ca5dfbc88e3767c435` |
| [avian-LICENSE-MIT.txt](LICENSES/third-party/adapted/avian-LICENSE-MIT.txt) | https://raw.githubusercontent.com/Jondolf/avian/81290423e146264120cf9711af716f6faf669717/LICENSE-MIT | `276427f23b007709dccecd902c44ca9b61d43d9b3778838c10f7bdfb4a311ab3` |
| [learn-wgpu-LICENSE.md](LICENSES/third-party/adapted/learn-wgpu-LICENSE.md) | https://raw.githubusercontent.com/sotrh/learn-wgpu/5c97f97b423958a7f6badbbbeb00102aab9f3341/LICENSE.md | `aef9d5b9188fd25958f6107e401aaf0d12894cc155fcd70f547d072c001597c6` |
| [gltf-tutorials-LICENSE.txt](LICENSES/third-party/adapted/gltf-tutorials-LICENSE.txt) | https://raw.githubusercontent.com/KhronosGroup/glTF-Tutorials/81ea5b235575e4cbc75e95088cc07a5bcbc77176/LICENSE | `20d98633e0cbf7a2bdde850b22f5b7ad69b8a3204cc6eb36e6721685cad7d63c` |
| [ltc-code-LICENSE.txt](LICENSES/third-party/adapted/ltc-code-LICENSE.txt) | https://raw.githubusercontent.com/selfshadow/ltc_code/31e5e96b54f98f33098f8503003119ba2231a1c6/LICENSE | `692a54e97fcadd0f04b14027386e53809c1dcf96de3e15b15af15731b15c1e94` |
| [glam-LICENSE-MIT.txt](LICENSES/third-party/adapted/glam-LICENSE-MIT.txt) | https://raw.githubusercontent.com/bitshifter/glam-rs/2e4443e70c709710dfb25958d866d29b11ed3e2b/LICENSE-MIT | `23f18e03dc49df91622fe2a76176497404e46ced8a715d9d2b67a7446571cca3` |
| [wasm-tools-LICENSE-MIT.txt](LICENSES/third-party/adapted/wasm-tools-LICENSE-MIT.txt) | https://raw.githubusercontent.com/bytecodealliance/wasm-tools/c42b6f1e79b4aa64cc5fa570d4bcaba3139a5f2c/LICENSE-MIT | `23f18e03dc49df91622fe2a76176497404e46ced8a715d9d2b67a7446571cca3` |
| [parking-lot-LICENSE-MIT.txt](LICENSES/third-party/adapted/parking-lot-LICENSE-MIT.txt) | https://raw.githubusercontent.com/Amanieu/parking_lot/e20a42cb18bb98b8e42a059fbb27253f9aea01b8/LICENSE-MIT | `c9a75f18b9ab2927829a208fc6aa2cf4e63b8420887ba29cdb265d6619ae82d5` |
| [convolve-LICENSE.txt](LICENSES/third-party/adapted/convolve-LICENSE.txt) | https://raw.githubusercontent.com/mikepound/convolve/7f579ada8ab8c426cc157bf5f200a94dfdb50830/LICENSE | `88d9b4eb60579c191ec391ca04c16130572d7eedc4a86daa58bf28c6e14c9bcd` |
| [filament-LICENSE.txt](LICENSES/third-party/adapted/filament-LICENSE.txt) | https://raw.githubusercontent.com/google/filament/e617d5e7de692885c60b940c521f4a9c4eb25e39/LICENSE | `02d70b593dd8e9355dd8e1ca8d13c303bee5bcaf3065b66ff6e4f534e1e6a2c1` |
| [arbitrary-LICENSE-MIT.txt](LICENSES/third-party/adapted/arbitrary-LICENSE-MIT.txt) | https://raw.githubusercontent.com/rust-fuzz/arbitrary/9807b599146c301a67e20692635352c9db70bff2/LICENSE-MIT | `15656cc11a8331f28c0986b8ab97220d3e76f98e60ed388b5ffad37dfac4710c` |

## Code in the WRECKSHOP tree

`sdk/`, `tools/`, `addons/`, `game/` and `editor/` hold no copied third-party
source and no third-party license headers. The interpreter and runtime adapters
in `sdk/runtimes/` and the sources in `tools/addons/` call the public
interfaces of Luau and Mono. These files come from the EGP-Wasm project,
see [open items](#open-items): the Luau adapter; `reactor.c`,
`defer.h`, `framework.s`, `network-deny.c` and `noncrypto.h` in
`sdk/runtimes/dotnet`; `bindings.proj` in `tools/addons/dotnet`; and
`tools/addons/dotnet/pack`, rewritten in Rust from that project's
`pack.mjs` and `validate.mjs`.

## Rust packages

Every package that Cargo resolves for the WRECKSHOP workspace, including
build-time packages. The first list is what the default Windows build uses
today. The second holds what only other platforms or optional features bring in,
so the two together are not the content of any one build. Paths are source in
this repository. The license and notice texts shipped in the crates.io packages
are in [rust-crates.txt](LICENSES/third-party/rust-crates.txt).

Where a package offers a choice, WRECKSHOP takes a permissive one. For
`ittapi` and `ittapi-sys` that is BSD-3-Clause, not GPL-2.0. For `r-efi` it is MIT
or Apache-2.0, not LGPL.

<!-- begin:rust -->

### Used by the Windows build

Default features on x86_64-pc-windows-gnullvm.

552 packages.

#### (Apache-2.0 OR MIT) AND BSD-3-Clause (1)

| Name | Version | Source |
| --- | --- | --- |
| encoding_rs | 0.8.44 | crates.io |

#### (MIT OR Apache-2.0) AND Unicode-3.0 (1)

| Name | Version | Source |
| --- | --- | --- |
| unicode-ident | 1.0.27 | crates.io |

#### 0BSD OR MIT OR Apache-2.0 (1)

| Name | Version | Source |
| --- | --- | --- |
| adler2 | 2.0.1 | crates.io |

#### Apache-2.0 (19)

| Name | Version | Source |
| --- | --- | --- |
| accesskit_winit | 0.34.3 | crates.io |
| approx | 0.5.1 | crates.io |
| bevy_rapier2d | 0.37.0 | engine/rapier/bindings/bevy_rapier/bevy_rapier2d |
| bevy_rapier3d | 0.37.0 | engine/rapier/bindings/bevy_rapier/bevy_rapier3d |
| codespan-reporting | 0.13.1 | crates.io |
| cpal | 0.18.2 | crates.io |
| debugid | 0.8.0 | crates.io |
| ktx2 | 0.5.0 | crates.io |
| nalgebra | 0.35.0 | crates.io |
| nalgebra-macros | 0.3.0 | crates.io |
| nonzero_ext | 0.3.0 | crates.io |
| parry2d | 0.31.1 | crates.io |
| parry3d | 0.31.1 | crates.io |
| rapier2d | 0.36.1 | engine/rapier/crates/rapier2d |
| rapier3d | 0.36.1 | engine/rapier/crates/rapier3d |
| simba | 0.10.2 | crates.io |
| spin_sleep | 1.3.4 | crates.io |
| spirv | 0.4.0+sdk-1.4.341.0 | crates.io |
| winit | 0.30.13 | crates.io |

#### Apache-2.0 / MIT (1)

| Name | Version | Source |
| --- | --- | --- |
| fnv | 1.0.7 | crates.io |

#### Apache-2.0 AND MIT (1)

| Name | Version | Source |
| --- | --- | --- |
| dpi | 0.1.2 | crates.io |

#### Apache-2.0 OR MIT (45)

| Name | Version | Source |
| --- | --- | --- |
| addr2line | 0.27.1 | crates.io |
| async-channel | 2.5.0 | crates.io |
| async-executor | 1.14.1 | crates.io |
| async-fs | 2.3.0 | crates.io |
| async-lock | 3.5.0 | crates.io |
| async-task | 4.8.0 | crates.io |
| atomic-waker | 1.1.2 | crates.io |
| autocfg | 1.5.2 | crates.io |
| bit-set | 0.11.1 | crates.io |
| bit-vec | 0.10.2 | crates.io |
| blocking | 1.7.0 | crates.io |
| chacha20 | 0.9.1 | crates.io |
| chacha20poly1305 | 0.10.1 | crates.io |
| concurrent-queue | 2.5.0 | crates.io |
| const-oid | 0.10.3 | crates.io |
| equivalent | 1.0.3 | crates.io |
| event-listener | 5.4.2 | crates.io |
| event-listener-strategy | 0.5.4 | crates.io |
| fastrand | 2.5.0 | crates.io |
| fontique | 0.14.0 | crates.io |
| futures-lite | 2.7.0 | crates.io |
| indexmap | 2.15.0 | crates.io |
| lalrpop-util | 0.23.2 | crates.io |
| linebender_resource_handle | 0.1.1 | crates.io |
| multiversion_no_op | 1.0.0 | crates.io |
| no_std_io2 | 0.9.4 | crates.io |
| ntapi | 0.4.3 | crates.io |
| object | 0.41.1 | crates.io |
| parking | 2.2.1 | crates.io |
| parlance | 0.1.2 | crates.io |
| parley | 0.14.0 | crates.io |
| parley_data | 0.14.0 | crates.io |
| parley_engine | 0.14.0 | crates.io |
| pin-project-lite | 0.2.19 | crates.io |
| poly1305 | 0.8.0 | crates.io |
| portable-atomic | 1.15.0 | crates.io |
| rustc-hash | 2.1.5 | crates.io |
| swash | 0.2.11 | crates.io |
| utf8_iter | 1.1.0 | crates.io |
| utf8parse | 0.2.2 | crates.io |
| utf_types | 1.0.0 | crates.io |
| uuid | 1.30.0 | crates.io |
| yazi | 0.2.2 | crates.io |
| zeno | 0.3.3 | crates.io |
| zeroize | 1.9.2 | crates.io |

#### Apache-2.0 OR MIT OR Zlib (2)

| Name | Version | Source |
| --- | --- | --- |
| macro_rules_attribute | 0.2.3 | crates.io |
| macro_rules_attribute-proc_macro | 0.2.3 | crates.io |

#### Apache-2.0 WITH LLVM-exception (30)

| Name | Version | Source |
| --- | --- | --- |
| cranelift-assembler-x64 | 0.140.0-dev | engine/wasmtime/cranelift/assembler-x64 |
| cranelift-assembler-x64-meta | 0.140.0-dev | engine/wasmtime/cranelift/assembler-x64/meta |
| cranelift-bforest | 0.140.0-dev | engine/wasmtime/cranelift/bforest |
| cranelift-bitset | 0.140.0-dev | engine/wasmtime/cranelift/bitset |
| cranelift-codegen | 0.140.0-dev | engine/wasmtime/cranelift/codegen |
| cranelift-codegen-meta | 0.140.0-dev | engine/wasmtime/cranelift/codegen/meta |
| cranelift-codegen-shared | 0.140.0-dev | engine/wasmtime/cranelift/codegen/shared |
| cranelift-control | 0.140.0-dev | engine/wasmtime/cranelift/control |
| cranelift-entity | 0.140.0-dev | engine/wasmtime/cranelift/entity |
| cranelift-frontend | 0.140.0-dev | engine/wasmtime/cranelift/frontend |
| cranelift-isle | 0.140.0-dev | engine/wasmtime/cranelift/isle/isle |
| cranelift-native | 0.140.0-dev | engine/wasmtime/cranelift/native |
| cranelift-srcgen | 0.140.0-dev | engine/wasmtime/cranelift/srcgen |
| pulley-interpreter | 53.0.0-dev | engine/wasmtime/pulley |
| pulley-macros | 53.0.0-dev | engine/wasmtime/pulley/macros |
| regalloc2 | 0.15.4 | crates.io |
| target-lexicon | 0.13.6 | crates.io |
| wasmtime | 53.0.0-dev | engine/wasmtime/crates/wasmtime |
| wasmtime-environ | 53.0.0-dev | engine/wasmtime/crates/environ |
| wasmtime-internal-cache | 53.0.0-dev | engine/wasmtime/crates/cache |
| wasmtime-internal-component-macro | 53.0.0-dev | engine/wasmtime/crates/component-macro |
| wasmtime-internal-component-util | 53.0.0-dev | engine/wasmtime/crates/component-util |
| wasmtime-internal-core | 53.0.0-dev | engine/wasmtime/crates/core |
| wasmtime-internal-cranelift | 53.0.0-dev | engine/wasmtime/crates/cranelift |
| wasmtime-internal-fiber | 53.0.0-dev | engine/wasmtime/crates/fiber |
| wasmtime-internal-jit-debug | 53.0.0-dev | engine/wasmtime/crates/jit-debug |
| wasmtime-internal-jit-icache-coherence | 53.0.0-dev | engine/wasmtime/crates/jit-icache-coherence |
| wasmtime-internal-unwinder | 53.0.0-dev | engine/wasmtime/crates/unwinder |
| wasmtime-internal-versioned-export-macros | 53.0.0-dev | engine/wasmtime/crates/versioned-export-macros |
| wasmtime-internal-wit-bindgen | 53.0.0-dev | engine/wasmtime/crates/wit-bindgen |

#### Apache-2.0 WITH LLVM-exception OR Apache-2.0 OR MIT (9)

| Name | Version | Source |
| --- | --- | --- |
| wasm-compose | 0.264.0 | crates.io |
| wasm-encoder | 0.264.0 | crates.io |
| wasm-metadata | 0.264.0 | crates.io |
| wasmparser | 0.264.0 | crates.io |
| wasmprinter | 0.264.0 | crates.io |
| wast | 264.0.0 | crates.io |
| wat | 1.264.0 | crates.io |
| wit-component | 0.264.0 | crates.io |
| wit-parser | 0.264.0 | crates.io |

#### Apache-2.0/MIT (3)

| Name | Version | Source |
| --- | --- | --- |
| gilrs | 0.11.2 | crates.io |
| gilrs-core | 0.6.8 | crates.io |
| rustc-hash | 1.1.0 | crates.io |

#### BSD-2-Clause OR Apache-2.0 OR MIT (2)

| Name | Version | Source |
| --- | --- | --- |
| zerocopy | 0.8.66 | crates.io |
| zerocopy-derive | 0.8.66 | crates.io |

#### BSD-3-Clause (4)

| Name | Version | Source |
| --- | --- | --- |
| ogg | 0.8.0 | crates.io |
| subtle | 2.6.1 | crates.io |
| zstd | 0.14.6 | crates.io |
| zstd-safe | 8.5.0 | crates.io |

#### BSD-3-Clause AND BSD-2-Clause (1)

| Name | Version | Source |
| --- | --- | --- |
| zstd-sys | 2.2.1+zstd.1.6.0 | crates.io |

#### BSD-3-Clause OR Apache-2.0 (2)

| Name | Version | Source |
| --- | --- | --- |
| moxcms | 0.8.2 | crates.io |
| pxfm | 0.2.5 | crates.io |

#### BSL-1.0 (1)

| Name | Version | Source |
| --- | --- | --- |
| xxhash-rust | 0.8.21 | crates.io |

#### CC0-1.0 OR Apache-2.0 OR Apache-2.0 WITH LLVM-exception (1)

| Name | Version | Source |
| --- | --- | --- |
| blake3 | 1.8.9 | crates.io |

#### CC0-1.0 OR MIT-0 OR Apache-2.0 (1)

| Name | Version | Source |
| --- | --- | --- |
| constant_time_eq | 0.6.2 | crates.io |

#### GPL-2.0-only OR BSD-3-Clause (2)

| Name | Version | Source |
| --- | --- | --- |
| ittapi | 0.4.0 | crates.io |
| ittapi-sys | 0.4.0 | crates.io |

#### ISC (1)

| Name | Version | Source |
| --- | --- | --- |
| libloading | 0.8.9 | crates.io |

#### MIT (41)

| Name | Version | Source |
| --- | --- | --- |
| bytes | 1.12.2 | crates.io |
| cfg_aliases | 0.2.2 | crates.io |
| const-fnv1a-hash | 1.1.0 | crates.io |
| convert_case | 0.10.0 | crates.io |
| dashmap | 6.2.1 | crates.io |
| derive_more | 2.1.1 | crates.io |
| derive_more-impl | 2.1.1 | crates.io |
| deterministic-hash | 1.0.2 | crates.io |
| generic-array | 0.14.7 | crates.io |
| governor | 0.10.4 | crates.io |
| harfrust | 0.16.2 | crates.io |
| inflections | 1.1.1 | crates.io |
| libm | 0.2.16 | crates.io |
| matchers | 0.2.0 | crates.io |
| mutants | 0.0.3 | crates.io |
| nu-ansi-term | 0.50.3 | crates.io |
| offset-allocator | 0.2.0 | crates.io |
| ordered-float | 5.5.1 | crates.io |
| parley_emoji | 0.14.0 | crates.io |
| quanta | 0.12.6 | crates.io |
| raw-cpuid | 11.6.0 | crates.io |
| ringbuffer | 0.16.0 | crates.io |
| ruzstd | 0.9.1 | crates.io |
| seahash | 4.1.0 | crates.io |
| sharded-slab | 0.1.7 | crates.io |
| simd-adler32 | 0.3.10 | crates.io |
| slab | 0.4.12 | crates.io |
| spin | 0.12.3 | crates.io |
| stackfuture | 0.3.1 | crates.io |
| synstructure | 0.14.0 | crates.io |
| sysinfo | 0.40.5 | crates.io |
| taffy | 0.17.0 | crates.io |
| tracing | 0.1.45 | crates.io |
| tracing-attributes | 0.1.32 | crates.io |
| tracing-core | 0.1.37 | crates.io |
| tracing-log | 0.2.0 | crates.io |
| tracing-subscriber | 0.3.24 | crates.io |
| twox-hash | 2.1.5 | crates.io |
| weak-table | 0.4.0 | crates.io |
| winnow | 1.0.5 | crates.io |
| zmij | 1.0.23 | crates.io |

#### MIT OR Apache-2.0 (316)

| Name | Version | Source |
| --- | --- | --- |
| accesskit | 0.25.2 | crates.io |
| accesskit_consumer | 0.39.3 | crates.io |
| accesskit_windows | 0.35.3 | crates.io |
| aead | 0.5.2 | crates.io |
| aeronet_io | 0.22.0 | crates.io |
| allocator-api2 | 0.2.22 | crates.io |
| annotate-snippets | 0.12.18 | crates.io |
| anstream | 1.0.1 | crates.io |
| anstyle | 1.0.15 | crates.io |
| anstyle-parse | 1.0.1 | crates.io |
| anstyle-query | 1.1.6 | crates.io |
| anstyle-wincon | 3.0.12 | crates.io |
| anyhow | 1.0.105 | crates.io |
| arbitrary | 1.5.0 | crates.io |
| arrayvec | 0.7.9 | crates.io |
| ash | 0.38.0+1.3.281 | crates.io |
| assert_type_match | 0.1.1 | crates.io |
| async-broadcast | 0.7.2 | crates.io |
| async-trait | 0.1.95 | crates.io |
| atomicow | 1.2.0 | crates.io |
| base64 | 0.23.1 | crates.io |
| bevy | 0.20.1+wreckshop | engine/bevy |
| bevy-settings | 0.20.0-dev | engine/bevy/crates/bevy_settings |
| bevy_a11y | 0.20.0-dev | engine/bevy/crates/bevy_a11y |
| bevy_animation | 0.20.0-dev | engine/bevy/crates/bevy_animation |
| bevy_animation_macros | 0.20.0-dev | engine/bevy/crates/bevy_animation/macros |
| bevy_annotations | 0.20.0-dev | engine/bevy/crates/bevy_annotations |
| bevy_anti_alias | 0.20.0-dev | engine/bevy/crates/bevy_anti_alias |
| bevy_app | 0.20.1+wreckshop | engine/bevy/crates/bevy_app |
| bevy_asset | 0.20.0-dev | engine/bevy/crates/bevy_asset |
| bevy_asset_macros | 0.20.0-dev | engine/bevy/crates/bevy_asset/macros |
| bevy_audio | 0.20.0-dev | engine/bevy/crates/bevy_audio |
| bevy_camera | 0.20.0-dev | engine/bevy/crates/bevy_camera |
| bevy_camera_controller | 0.20.0-dev | engine/bevy/crates/bevy_camera_controller |
| bevy_clipboard | 0.20.0-dev | engine/bevy/crates/bevy_clipboard |
| bevy_color | 0.20.1+wreckshop | engine/bevy/crates/bevy_color |
| bevy_core_pipeline | 0.20.0-dev | engine/bevy/crates/bevy_core_pipeline |
| bevy_curve | 0.20.1+wreckshop | engine/bevy/crates/bevy_curve |
| bevy_derive | 0.20.1+wreckshop | engine/bevy/crates/bevy_derive |
| bevy_diagnostic | 0.20.1+wreckshop | engine/bevy/crates/bevy_diagnostic |
| bevy_ecs | 0.20.1+wreckshop | engine/bevy/crates/bevy_ecs |
| bevy_ecs_macro_logic | 0.20.0-dev | engine/bevy/crates/bevy_ecs/macro_logic |
| bevy_ecs_macros | 0.20.0-dev | engine/bevy/crates/bevy_ecs/macros |
| bevy_encase_derive | 0.20.0-dev | engine/bevy/crates/bevy_encase_derive |
| bevy_extract | 0.20.0-dev | engine/bevy/crates/bevy_extract |
| bevy_extract_macros | 0.20.0-dev | engine/bevy/crates/bevy_extract/macros |
| bevy_fuzzy | 0.20.0-dev | engine/bevy/crates/bevy_fuzzy |
| bevy_gilrs | 0.20.0-dev | engine/bevy/crates/bevy_gilrs |
| bevy_gizmos | 0.20.0-dev | engine/bevy/crates/bevy_gizmos |
| bevy_gizmos_macros | 0.20.0-dev | engine/bevy/crates/bevy_gizmos/macros |
| bevy_gizmos_render | 0.20.0-dev | engine/bevy/crates/bevy_gizmos_render |
| bevy_gltf | 0.20.0-dev | engine/bevy/crates/bevy_gltf |
| bevy_image | 0.20.0-dev | engine/bevy/crates/bevy_image |
| bevy_input | 0.20.1+wreckshop | engine/bevy/crates/bevy_input |
| bevy_input_focus | 0.20.0-dev | engine/bevy/crates/bevy_input_focus |
| bevy_internal | 0.20.0-dev | engine/bevy/crates/bevy_internal |
| bevy_light | 0.20.0-dev | engine/bevy/crates/bevy_light |
| bevy_log | 0.20.1+wreckshop | engine/bevy/crates/bevy_log |
| bevy_macro_utils | 0.20.0-dev | engine/bevy/crates/bevy_macro_utils |
| bevy_material | 0.20.0-dev | engine/bevy/crates/bevy_material |
| bevy_material_macros | 0.20.0-dev | engine/bevy/crates/bevy_material/macros |
| bevy_math | 0.20.1+wreckshop | engine/bevy/crates/bevy_math |
| bevy_mesh | 0.20.0-dev | engine/bevy/crates/bevy_mesh |
| bevy_pbr | 0.20.0-dev | engine/bevy/crates/bevy_pbr |
| bevy_picking | 0.20.0-dev | engine/bevy/crates/bevy_picking |
| bevy_platform | 0.20.1+wreckshop | engine/bevy/crates/bevy_platform |
| bevy_post_process | 0.20.0-dev | engine/bevy/crates/bevy_post_process |
| bevy_ptr | 0.20.1+wreckshop | engine/bevy/crates/bevy_ptr |
| bevy_reflect | 0.20.1+wreckshop | engine/bevy/crates/bevy_reflect |
| bevy_reflect_derive | 0.20.0-dev | engine/bevy/crates/bevy_reflect/derive |
| bevy_render | 0.20.0-dev | engine/bevy/crates/bevy_render |
| bevy_render_macros | 0.20.0-dev | engine/bevy/crates/bevy_render/macros |
| bevy_replicon | 0.45.11 | engine/bevy_replicon |
| bevy_scene | 0.20.0-dev | engine/bevy/crates/bevy_scene |
| bevy_scene_macros | 0.20.0-dev | engine/bevy/crates/bevy_scene/macros |
| bevy_shader | 0.20.0-dev | engine/bevy/crates/bevy_shader |
| bevy_shape | 0.20.1+wreckshop | engine/bevy/crates/bevy_shape |
| bevy_solari | 0.20.0-dev | engine/bevy/crates/bevy_solari |
| bevy_sprite | 0.20.0-dev | engine/bevy/crates/bevy_sprite |
| bevy_sprite_render | 0.20.0-dev | engine/bevy/crates/bevy_sprite_render |
| bevy_state | 0.20.1+wreckshop | engine/bevy/crates/bevy_state |
| bevy_state_macros | 0.20.0-dev | engine/bevy/crates/bevy_state/macros |
| bevy_tasks | 0.20.0-dev | engine/bevy/crates/bevy_tasks |
| bevy_text | 0.20.1+wreckshop | engine/bevy/crates/bevy_text |
| bevy_time | 0.20.1+wreckshop | engine/bevy/crates/bevy_time |
| bevy_transform | 0.20.1+wreckshop | engine/bevy/crates/bevy_transform |
| bevy_ui | 0.20.1+wreckshop | engine/bevy/crates/bevy_ui |
| bevy_ui_render | 0.20.0-dev | engine/bevy/crates/bevy_ui_render |
| bevy_ui_widgets | 0.20.1+wreckshop | engine/bevy/crates/bevy_ui_widgets |
| bevy_utils | 0.20.1+wreckshop | engine/bevy/crates/bevy_utils |
| bevy_window | 0.20.0-dev | engine/bevy/crates/bevy_window |
| bevy_winit | 0.20.1+wreckshop | engine/bevy/crates/bevy_winit |
| bevy_world_serialization | 0.20.0-dev | engine/bevy/crates/bevy_world_serialization |
| bitflags | 2.13.3 | crates.io |
| block-buffer | 0.10.4 | crates.io |
| block-buffer | 0.12.3 | crates.io |
| bumpalo | 3.20.4 | crates.io |
| cc | 1.16.0 | crates.io |
| cfg-if | 1.0.5 | crates.io |
| chacha20 | 0.10.2 | crates.io |
| chrono | 0.4.46 | crates.io |
| cipher | 0.4.4 | crates.io |
| cobs | 0.3.0 | crates.io |
| colorchoice | 1.0.6 | crates.io |
| const_soft_float | 0.1.4 | crates.io |
| constgebra | 0.1.4 | crates.io |
| cpp_demangle | 0.6.0 | crates.io |
| cpufeatures | 0.2.17 | crates.io |
| cpufeatures | 0.3.2 | crates.io |
| crc32fast | 1.5.6 | crates.io |
| crossbeam-channel | 0.5.17 | crates.io |
| crossbeam-deque | 0.8.8 | crates.io |
| crossbeam-epoch | 0.9.21 | crates.io |
| crossbeam-queue | 0.3.14 | crates.io |
| crossbeam-utils | 0.8.23 | crates.io |
| crypto-common | 0.1.7 | crates.io |
| crypto-common | 0.2.2 | crates.io |
| ctrlc | 3.5.4 | crates.io |
| dasp_sample | 0.11.0 | crates.io |
| digest | 0.10.7 | crates.io |
| digest | 0.11.3 | crates.io |
| directories | 6.0.0 | crates.io |
| dirs-sys | 0.5.0 | crates.io |
| displaydoc | 0.2.7 | crates.io |
| disqualified | 1.1.0 | crates.io |
| document-features | 0.2.12 | crates.io |
| downcast-rs | 2.0.2 | crates.io |
| either | 1.19.0 | crates.io |
| ena | 0.14.4 | crates.io |
| erased-serde | 0.4.12 | crates.io |
| euclid | 0.22.14 | crates.io |
| fdeflate | 0.3.7 | crates.io |
| find-msvc-tools | 0.1.18 | crates.io |
| fixedbitset | 0.5.9 | crates.io |
| flate2 | 1.2.0 | crates.io |
| font-types | 0.12.7 | crates.io |
| futures | 0.3.34 | crates.io |
| futures-channel | 0.3.34 | crates.io |
| futures-core | 0.3.34 | crates.io |
| futures-io | 0.3.34 | crates.io |
| futures-macro | 0.3.34 | crates.io |
| futures-sink | 0.3.34 | crates.io |
| futures-task | 0.3.34 | crates.io |
| futures-util | 0.3.34 | crates.io |
| fxprof-processed-profile | 0.8.1 | crates.io |
| getrandom | 0.2.17 | crates.io |
| getrandom | 0.3.4 | crates.io |
| getrandom | 0.4.4 | crates.io |
| gimli | 0.34.1 | crates.io |
| glam | 0.33.12 | crates.io |
| glamx | 0.3.1 | crates.io |
| glob | 0.3.4 | crates.io |
| gltf | 1.4.1 | crates.io |
| gltf-derive | 1.4.1 | crates.io |
| gltf-json | 1.4.1 | crates.io |
| gpu-allocator | 0.28.0 | crates.io |
| half | 2.7.1 | crates.io |
| hash32 | 0.3.1 | crates.io |
| hashbrown | 0.14.5 | crates.io |
| hashbrown | 0.15.5 | crates.io |
| hashbrown | 0.16.1 | crates.io |
| hashbrown | 0.17.2 | crates.io |
| heapless | 0.8.0 | crates.io |
| heck | 0.5.0 | crates.io |
| hexasphere | 19.0.0 | crates.io |
| hybrid-array | 0.4.16 | crates.io |
| image | 0.25.10 | crates.io |
| inout | 0.1.4 | crates.io |
| inventory | 0.3.29 | crates.io |
| is_terminal_polyfill | 1.70.2 | crates.io |
| itertools | 0.15.0 | crates.io |
| itoa | 1.0.19 | crates.io |
| jobserver | 0.1.36 | crates.io |
| lazy_static | 1.5.1 | crates.io |
| leb128fmt | 0.1.0 | crates.io |
| lewton | 0.10.2 | crates.io |
| libc | 0.2.192 | crates.io |
| lightyear | 0.31.0 | engine/lightyear/crates/core/lightyear |
| lightyear_connection | 0.31.0 | engine/lightyear/crates/connection/connection |
| lightyear_core | 0.31.0 | engine/lightyear/crates/core/core |
| lightyear_frame_interpolation | 0.31.0 | engine/lightyear/crates/core/frame_interpolation |
| lightyear_interpolation | 0.31.0 | engine/lightyear/crates/replication/interpolation |
| lightyear_link | 0.31.0 | engine/lightyear/crates/io/link |
| lightyear_messages | 0.31.0 | engine/lightyear/crates/transport/messages |
| lightyear_netcode | 0.31.0 | engine/lightyear/crates/connection/netcode |
| lightyear_prediction | 0.31.0 | engine/lightyear/crates/replication/prediction |
| lightyear_replication | 0.31.0 | engine/lightyear/crates/replication/replication |
| lightyear_serde | 0.31.0 | engine/lightyear/crates/transport/serde |
| lightyear_sync | 0.31.0 | engine/lightyear/crates/core/sync |
| lightyear_transport | 0.31.0 | engine/lightyear/crates/transport/transport |
| lightyear_udp | 0.31.0 | engine/lightyear/crates/io/udp |
| lightyear_utils | 0.31.0 | engine/lightyear/crates/core/utils |
| litrs | 1.1.0 | crates.io |
| lock_api | 0.4.14 | crates.io |
| log | 0.4.35 | crates.io |
| logos | 0.16.2 | crates.io |
| logos-codegen | 0.16.2 | crates.io |
| logos-derive | 0.16.2 | crates.io |
| memmap2 | 0.9.12 | crates.io |
| naga | 31.0.1 | crates.io |
| naga-types | 31.0.1 | crates.io |
| nonmax | 0.5.5 | crates.io |
| num-bigint | 0.4.8 | crates.io |
| num-complex | 0.4.6 | crates.io |
| num-derive | 0.5.1 | crates.io |
| num-integer | 0.1.47 | crates.io |
| num-rational | 0.4.2 | crates.io |
| num-traits | 0.2.19 | crates.io |
| once_cell | 1.21.4 | crates.io |
| once_cell_polyfill | 1.70.2 | crates.io |
| opaque-debug | 0.3.1 | crates.io |
| parking_lot | 0.12.5 | crates.io |
| parking_lot_core | 0.9.12 | crates.io |
| pastey | 0.2.4 | crates.io |
| percent-encoding | 2.3.2 | crates.io |
| petgraph | 0.6.5 | crates.io |
| petgraph | 0.8.3 | crates.io |
| piper | 0.2.5 | crates.io |
| pkg-config | 0.3.34 | crates.io |
| png | 0.18.1 | crates.io |
| postcard | 1.2.0 | crates.io |
| postcard-derive | 0.2.3 | crates.io |
| ppv-lite86 | 0.2.21 | crates.io |
| presser | 0.3.1 | crates.io |
| proc-macro2 | 1.0.113 | crates.io |
| profiling | 1.0.18 | crates.io |
| profiling-procmacros | 1.0.18 | crates.io |
| quote | 1.0.47 | crates.io |
| radsort | 0.1.1 | crates.io |
| rand | 0.10.5 | crates.io |
| rand | 0.9.5 | crates.io |
| rand_chacha | 0.9.0 | crates.io |
| rand_core | 0.10.1 | crates.io |
| rand_core | 0.6.4 | crates.io |
| rand_core | 0.9.5 | crates.io |
| rand_distr | 0.6.0 | crates.io |
| range-alloc | 0.1.5 | crates.io |
| rayon | 1.12.0 | crates.io |
| rayon-core | 1.13.0 | crates.io |
| read-fonts | 0.47.0 | crates.io |
| regex-automata | 0.4.19 | crates.io |
| regex-syntax | 0.8.12 | crates.io |
| renderdoc-sys | 1.1.0 | crates.io |
| robust | 1.2.0 | crates.io |
| rodio | 0.23.0 | crates.io |
| ron | 0.12.3 | crates.io |
| rstar | 0.13.1 | crates.io |
| rustc_version | 0.4.1 | crates.io |
| rustversion | 1.0.23 | crates.io |
| scopeguard | 1.2.0 | crates.io |
| semver | 1.0.28 | crates.io |
| serde | 1.0.230 | crates.io |
| serde_core | 1.0.230 | crates.io |
| serde_derive | 1.0.230 | crates.io |
| serde_json | 1.0.157 | crates.io |
| serde_spanned | 1.1.3 | crates.io |
| sha2 | 0.10.9 | crates.io |
| sha2 | 0.11.3 | crates.io |
| shlex | 2.0.1 | crates.io |
| simdutf8 | 0.1.5 | crates.io |
| skrifa | 0.50.0 | crates.io |
| smallbitvec | 2.6.1 | crates.io |
| smallvec | 1.16.7 | crates.io |
| smol_str | 0.2.2 | crates.io |
| spade | 2.15.1 | crates.io |
| spinning_top | 0.3.1 | crates.io |
| stable_deref_trait | 1.2.1 | crates.io |
| static_assertions | 1.1.0 | crates.io |
| syn | 2.0.119 | crates.io |
| syn | 3.0.12 | crates.io |
| thiserror | 2.0.27 | crates.io |
| thiserror-impl | 2.0.27 | crates.io |
| thread_local | 1.1.10 | crates.io |
| toml | 1.2.3+spec-1.1.0 | crates.io |
| toml_datetime | 1.1.3+spec-1.1.0 | crates.io |
| toml_edit | 0.25.22+spec-1.1.0 | crates.io |
| toml_parser | 1.1.7+spec-1.1.0 | crates.io |
| toml_writer | 1.2.0+spec-1.1.0 | crates.io |
| typeid | 1.0.3 | crates.io |
| typenum | 1.20.1 | crates.io |
| unicode-segmentation | 1.14.0 | crates.io |
| unicode-width | 0.2.3 | crates.io |
| unicode-xid | 0.2.6 | crates.io |
| universal-hash | 0.5.1 | crates.io |
| unsynn | 0.3.0 | crates.io |
| variadics_please | 2.0.0 | crates.io |
| web-time | 1.1.0 | crates.io |
| wesl | 0.6.0 | crates.io |
| wesl-core | 0.1.0 | crates.io |
| wesl-macros | 0.6.0 | crates.io |
| wgpu | 31.0.1 | crates.io |
| wgpu-core | 31.0.1 | crates.io |
| wgpu-core-deps-windows | 31.0.1 | crates.io |
| wgpu-hal | 31.0.1 | crates.io |
| wgpu-naga-bridge | 31.0.1 | crates.io |
| wgpu-sync | 31.0.1 | crates.io |
| wgpu-types | 31.0.1 | crates.io |
| wgsl-parse | 0.6.0 | crates.io |
| wgsl-types | 0.6.0 | crates.io |
| windows | 0.62.2 | crates.io |
| windows-collections | 0.3.2 | crates.io |
| windows-core | 0.62.2 | crates.io |
| windows-future | 0.3.2 | crates.io |
| windows-implement | 0.60.2 | crates.io |
| windows-interface | 0.59.3 | crates.io |
| windows-link | 0.101.0 | crates.io |
| windows-link | 0.2.1 | crates.io |
| windows-numerics | 0.3.1 | crates.io |
| windows-result | 0.4.1 | crates.io |
| windows-strings | 0.5.1 | crates.io |
| windows-sys | 0.101.0 | crates.io |
| windows-sys | 0.52.0 | crates.io |
| windows-sys | 0.61.2 | crates.io |
| windows-targets | 0.52.6 | crates.io |
| windows-threading | 0.2.1 | crates.io |
| windows_x86_64_gnullvm | 0.52.6 | crates.io |

#### MIT OR Apache-2.0 OR Zlib (2)

| Name | Version | Source |
| --- | --- | --- |
| cursor-icon | 1.2.0 | crates.io |
| raw-window-handle | 0.6.2 | crates.io |

#### MIT OR Zlib OR Apache-2.0 (2)

| Name | Version | Source |
| --- | --- | --- |
| miniz_oxide | 0.8.9 | crates.io |
| miniz_oxide | 0.9.1 | crates.io |

#### MIT-0 (3)

| Name | Version | Source |
| --- | --- | --- |
| encase | 0.13.0 | crates.io |
| encase_derive | 0.13.0 | crates.io |
| encase_derive_impl | 0.13.0 | crates.io |

#### MIT/Apache-2.0 (21)

| Name | Version | Source |
| --- | --- | --- |
| az | 1.3.0 | crates.io |
| core_detect | 1.0.0 | crates.io |
| fixed | 1.32.0 | crates.io |
| fixedbitset | 0.4.2 | crates.io |
| futures-timer | 3.0.4 | crates.io |
| guillotiere | 0.7.0 | crates.io |
| id-arena | 2.3.0 | crates.io |
| lexical | 7.0.5 | crates.io |
| lexical-core | 1.0.6 | crates.io |
| lexical-parse-float | 1.0.6 | crates.io |
| lexical-parse-integer | 1.0.6 | crates.io |
| lexical-util | 1.0.7 | crates.io |
| lexical-write-float | 1.0.6 | crates.io |
| lexical-write-integer | 1.0.6 | crates.io |
| matrixmultiply | 0.3.11 | crates.io |
| rawpointer | 0.2.1 | crates.io |
| rectangle-pack | 0.4.2 | crates.io |
| rustc-demangle | 0.1.28 | crates.io |
| vec_map | 0.8.2 | crates.io |
| version_check | 0.9.5 | crates.io |
| winapi | 0.3.9 | crates.io |

#### MPL-2.0 (1)

| Name | Version | Source |
| --- | --- | --- |
| option-ext | 0.2.0 | crates.io |

#### Unicode-3.0 (22)

| Name | Version | Source |
| --- | --- | --- |
| icu_collections | 2.4.0 | crates.io |
| icu_locale_core | 2.4.0 | crates.io |
| icu_locale_fallback | 2.4.0 | crates.io |
| icu_locale_fallback_data | 2.4.0 | crates.io |
| icu_normalizer | 2.4.0 | crates.io |
| icu_normalizer_data | 2.4.0 | crates.io |
| icu_properties | 2.4.0 | crates.io |
| icu_properties_data | 2.4.0 | crates.io |
| icu_provider | 2.4.0 | crates.io |
| icu_segmenter | 2.4.0 | crates.io |
| icu_segmenter_data | 2.4.0 | crates.io |
| litemap | 0.8.3 | crates.io |
| potential_utf | 0.1.6 | crates.io |
| tinystr | 0.8.5 | crates.io |
| writeable | 0.6.4 | crates.io |
| yoke | 0.8.4 | crates.io |
| yoke-derive | 0.8.4 | crates.io |
| zerofrom | 0.1.8 | crates.io |
| zerofrom-derive | 0.1.8 | crates.io |
| zerotrie | 0.2.5 | crates.io |
| zerovec | 0.11.9 | crates.io |
| zerovec-derive | 0.11.7 | crates.io |

#### Unlicense OR MIT (6)

| Name | Version | Source |
| --- | --- | --- |
| aho-corasick | 1.1.5 | crates.io |
| byteorder | 1.5.1 | crates.io |
| byteorder-lite | 0.1.0 | crates.io |
| memchr | 2.8.4 | crates.io |
| termcolor | 1.4.1 | crates.io |
| winapi-util | 0.1.11 | crates.io |

#### Zlib (5)

| Name | Version | Source |
| --- | --- | --- |
| const_panic | 0.2.17 | crates.io |
| foldhash | 0.1.5 | crates.io |
| foldhash | 0.2.0 | crates.io |
| slotmap | 1.1.1 | crates.io |
| typewit | 1.15.2 | crates.io |

#### Zlib AND (MIT OR Apache-2.0) (1)

| Name | Version | Source |
| --- | --- | --- |
| bevy_mikktspace | 1.0.0 | crates.io |

#### Zlib OR Apache-2.0 OR MIT (4)

| Name | Version | Source |
| --- | --- | --- |
| bytemuck | 1.25.2 | crates.io |
| bytemuck_derive | 1.12.1 | crates.io |
| tinyvec | 1.13.3 | crates.io |
| wide | 1.8.0 | crates.io |

### Other platforms and optional features only

Not part of the default Windows build. Linux, macOS, web, mobile and optional features bring these in.

382 packages.

#### Apache-2.0 (16)

| Name | Version | Source |
| --- | --- | --- |
| ab_glyph | 0.2.33 | crates.io |
| ab_glyph_rasterizer | 0.1.10 | crates.io |
| ciborium | 0.2.2 | crates.io |
| ciborium-io | 0.2.2 | crates.io |
| ciborium-ll | 0.2.2 | crates.io |
| flagset | 0.4.7 | crates.io |
| gethostname | 1.1.0 | crates.io |
| gl_generator | 0.14.0 | crates.io |
| glutin_wgl_sys | 0.6.1 | crates.io |
| khronos_api | 3.1.0 | crates.io |
| owned_ttf_parser | 0.25.3 | crates.io |
| parry2d-f64 | 0.31.1 | crates.io |
| parry3d-f64 | 0.31.1 | crates.io |
| serde_flexitos | 0.2.2 | crates.io |
| sketches-ddsketch | 0.4.2 | crates.io |
| sync_wrapper | 1.0.3 | crates.io |

#### Apache-2.0 AND ISC (1)

| Name | Version | Source |
| --- | --- | --- |
| ring | 0.17.14 | crates.io |

#### Apache-2.0 OR ISC OR MIT (2)

| Name | Version | Source |
| --- | --- | --- |
| rustls | 0.23.49 | crates.io |
| rustls-native-certs | 0.8.5 | crates.io |

#### Apache-2.0 OR MIT (34)

| Name | Version | Source |
| --- | --- | --- |
| arbitrary-chunks | 0.4.1 | crates.io |
| async-io | 2.7.0 | crates.io |
| base64ct | 1.8.3 | crates.io |
| bit-vec | 0.9.1 | crates.io |
| block-pseudorand | 0.1.2 | crates.io |
| chiapos-chacha8 | 0.1.0 | crates.io |
| criterion | 0.5.1 | crates.io |
| der | 0.8.3 | crates.io |
| der_derive | 0.8.0 | crates.io |
| fearless_simd | 1.4.0 | crates.io |
| filtra | 0.1.1 | crates.io |
| filtra_core | 0.1.1 | crates.io |
| filtra_kernels | 0.1.1 | crates.io |
| filtra_types | 0.1.1 | crates.io |
| idna_adapter | 1.2.2 | crates.io |
| kurbo | 0.13.2 | crates.io |
| pem-rfc7468 | 1.0.0 | crates.io |
| pin-project | 1.2.0 | crates.io |
| pin-project-internal | 1.2.0 | crates.io |
| polling | 3.12.0 | crates.io |
| portable-atomic-util | 0.2.8 | crates.io |
| rdst | 0.20.14 | crates.io |
| resvg | 0.51.0 | crates.io |
| simd_cesu8 | 1.2.1 | crates.io |
| simplecss | 0.2.2 | crates.io |
| spki | 0.8.1 | crates.io |
| svgtypes | 0.16.2 | crates.io |
| tinytemplate | 1.2.1 | crates.io |
| tls_codec | 0.4.2 | crates.io |
| tls_codec_derive | 0.4.2 | crates.io |
| usvg | 0.51.0 | crates.io |
| uuid-rng-internal | 1.30.0 | crates.io |
| x509-cert | 0.3.2 | crates.io |
| zeroize_derive | 1.5.0 | crates.io |

#### Apache-2.0 WITH LLVM-exception OR Apache-2.0 OR MIT (7)

| Name | Version | Source |
| --- | --- | --- |
| linux-raw-sys | 0.12.1 | crates.io |
| linux-raw-sys | 0.4.15 | crates.io |
| rustix | 0.38.44 | crates.io |
| rustix | 1.1.7 | crates.io |
| wasi | 0.11.1+wasi-snapshot-preview1 | crates.io |
| wasip2 | 1.0.4+wasi-0.2.12 | crates.io |
| wit-bindgen | 0.57.1 | crates.io |

#### Apache-2.0/MIT (2)

| Name | Version | Source |
| --- | --- | --- |
| alsa | 0.11.0 | crates.io |
| console_error_panic_hook | 0.1.7 | crates.io |

#### BSD-2-Clause (2)

| Name | Version | Source |
| --- | --- | --- |
| arrayref | 0.3.9 | crates.io |
| octets | 0.3.7 | crates.io |

#### BSD-2-Clause OR MIT OR Apache-2.0 (2)

| Name | Version | Source |
| --- | --- | --- |
| mach2 | 0.6.0 | crates.io |
| mach2 | 0.8.1 | crates.io |

#### BSD-3-Clause (4)

| Name | Version | Source |
| --- | --- | --- |
| tiny-skia | 0.11.4 | crates.io |
| tiny-skia | 0.12.0 | crates.io |
| tiny-skia-path | 0.11.4 | crates.io |
| tiny-skia-path | 0.12.0 | crates.io |

#### BSD-3-Clause OR MIT OR Apache-2.0 (2)

| Name | Version | Source |
| --- | --- | --- |
| num_enum | 0.7.7 | crates.io |
| num_enum_derive | 0.7.7 | crates.io |

#### BSL-1.0 (2)

| Name | Version | Source |
| --- | --- | --- |
| clipboard-win | 5.5.1 | crates.io |
| error-code | 3.4.1 | crates.io |

#### CC0-1.0 OR MIT-0 OR Apache-2.0 (1)

| Name | Version | Source |
| --- | --- | --- |
| dunce | 1.0.5 | crates.io |

#### ISC (4)

| Name | Version | Source |
| --- | --- | --- |
| inotify | 0.11.5 | crates.io |
| inotify-sys | 0.1.8 | crates.io |
| rustls-webpki | 0.103.17 | crates.io |
| untrusted | 0.9.0 | crates.io |

#### ISC AND (Apache-2.0 OR ISC) (1)

| Name | Version | Source |
| --- | --- | --- |
| aws-lc-rs | 1.20.0 | crates.io |

#### ISC AND (Apache-2.0 OR ISC) AND Apache-2.0 AND MIT AND BSD-3-Clause AND (Apache-2.0 OR ISC OR MIT) AND (Apache-2.0 OR ISC OR MIT-0) (1)

| Name | Version | Source |
| --- | --- | --- |
| aws-lc-sys | 0.48.0 | crates.io |

#### MIT (94)

| Name | Version | Source |
| --- | --- | --- |
| alsa-sys | 0.4.0 | crates.io |
| block2 | 0.5.1 | crates.io |
| block2 | 0.6.2 | crates.io |
| calloop | 0.13.0 | crates.io |
| calloop-wayland-source | 0.3.0 | crates.io |
| crunchy | 0.2.4 | crates.io |
| data-encoding | 2.12.0 | crates.io |
| dispatch | 0.2.0 | crates.io |
| dlib | 0.5.3 | crates.io |
| endian-type | 0.2.0 | crates.io |
| float-cmp | 0.9.0 | crates.io |
| httlib-huffman | 0.3.4 | crates.io |
| http-body | 1.1.0 | crates.io |
| http-body-util | 0.1.5 | crates.io |
| hyper | 1.13.1 | crates.io |
| imagesize | 0.15.0 | crates.io |
| is-terminal | 0.4.17 | crates.io |
| libredox | 0.1.25 | crates.io |
| libudev-sys | 0.1.4 | crates.io |
| loom | 0.7.3 | crates.io |
| metrics | 0.25.1 | crates.io |
| metrics-util | 0.21.0 | crates.io |
| mio | 1.2.6 | crates.io |
| nibble_vec | 0.1.0 | crates.io |
| nix | 0.31.4 | crates.io |
| nix | 0.32.0 | crates.io |
| nom | 7.1.3 | crates.io |
| nom | 8.0.0 | crates.io |
| objc-sys | 0.3.5 | crates.io |
| objc2 | 0.5.3 | crates.io |
| objc2 | 0.6.5 | crates.io |
| objc2-app-kit | 0.2.2 | crates.io |
| objc2-cloud-kit | 0.2.2 | crates.io |
| objc2-contacts | 0.2.2 | crates.io |
| objc2-core-data | 0.2.2 | crates.io |
| objc2-core-image | 0.2.2 | crates.io |
| objc2-core-location | 0.2.2 | crates.io |
| objc2-encode | 4.1.0 | crates.io |
| objc2-foundation | 0.2.2 | crates.io |
| objc2-foundation | 0.3.2 | crates.io |
| objc2-link-presentation | 0.2.2 | crates.io |
| objc2-metal | 0.2.2 | crates.io |
| objc2-quartz-core | 0.2.2 | crates.io |
| objc2-symbols | 0.2.2 | crates.io |
| objc2-ui-kit | 0.2.2 | crates.io |
| objc2-uniform-type-identifiers | 0.2.2 | crates.io |
| objc2-user-notifications | 0.2.2 | crates.io |
| oorandom | 11.1.5 | crates.io |
| orbclient | 0.3.55 | crates.io |
| os_pipe | 1.2.4 | crates.io |
| pem | 3.0.6 | crates.io |
| pem | 4.0.1 | crates.io |
| pico-args | 0.5.0 | crates.io |
| plotters | 0.3.7 | crates.io |
| plotters-backend | 0.3.7 | crates.io |
| plotters-svg | 0.3.7 | crates.io |
| quick-xml | 0.41.0 | crates.io |
| radix_trie | 0.3.1 | crates.io |
| redox_syscall | 0.4.1 | crates.io |
| redox_syscall | 0.5.18 | crates.io |
| redox_syscall | 0.9.5 | crates.io |
| redox_users | 0.5.3 | crates.io |
| rgb | 0.8.53 | crates.io |
| schannel | 0.1.31 | crates.io |
| sctk-adwaita | 0.10.1 | crates.io |
| smithay-client-toolkit | 0.19.2 | crates.io |
| strict-num | 0.1.1 | crates.io |
| strsim | 0.11.1 | crates.io |
| synstructure | 0.13.2 | crates.io |
| tokio | 1.55.1 | crates.io |
| tokio-macros | 2.7.2 | crates.io |
| tokio-tungstenite | 0.30.0 | crates.io |
| tree_magic_mini | 3.2.2 | crates.io |
| valuable | 0.1.1 | crates.io |
| voracious_radix_sort | 1.2.2 | crates.io |
| wayland-backend | 0.3.17 | crates.io |
| wayland-client | 0.31.15 | crates.io |
| wayland-csd-frame | 0.3.0 | crates.io |
| wayland-cursor | 0.31.14 | crates.io |
| wayland-protocols | 0.32.13 | crates.io |
| wayland-protocols-plasma | 0.3.12 | crates.io |
| wayland-protocols-wlr | 0.3.12 | crates.io |
| wayland-scanner | 0.31.11 | crates.io |
| wayland-sys | 0.31.11 | crates.io |
| web-sys-async-io | 0.6.0 | crates.io |
| web-sys-stream-utils | 0.2.7 | crates.io |
| web-wt-sys | 0.3.2 | crates.io |
| x11-dl | 2.21.0 | crates.io |
| xcursor | 0.3.12 | crates.io |
| xkbcommon-dl | 0.4.2 | crates.io |
| xml-rs | 0.8.29 | crates.io |
| xwt-core | 0.10.0 | crates.io |
| xwt-web | 0.22.1 | crates.io |
| xwt-wtransport | 0.20.1 | crates.io |

#### MIT / Apache-2.0 (2)

| Name | Version | Source |
| --- | --- | --- |
| steamworks | 0.13.1 | crates.io |
| steamworks-sys | 0.13.0 | crates.io |

#### MIT OR Apache-2.0 (162)

| Name | Version | Source |
| --- | --- | --- |
| accesskit_ios | 0.3.0 | crates.io |
| accesskit_macos | 0.27.3 | crates.io |
| adler32furious | 0.1.2 | crates.io |
| aeronet_steam | 0.22.0 | crates.io |
| aeronet_tokio_runtime | 0.22.0 | crates.io |
| aeronet_websocket | 0.22.0 | crates.io |
| aeronet_webtransport | 0.22.0 | crates.io |
| ahash | 0.8.17 | crates.io |
| android-activity | 0.6.2 | crates.io |
| android_log-sys | 0.3.2 | crates.io |
| android_system_properties | 0.1.7 | crates.io |
| anes | 0.1.6 | crates.io |
| arboard | 3.7.0 | crates.io |
| as-raw-xcb-connection | 1.0.1 | crates.io |
| asn1-rs | 0.7.2 | crates.io |
| asn1-rs-derive | 0.6.0 | crates.io |
| avian2d | 0.8.0 | crates.io |
| avian3d | 0.8.0 | crates.io |
| avian_derive | 0.2.3 | crates.io |
| base64 | 0.22.1 | crates.io |
| bevy-steamworks | 0.17.0 | engine/bevy_steamworks |
| bevy_android | 0.20.0-dev | engine/bevy/crates/bevy_android |
| bevy_dev_tools | 0.20.0-dev | engine/bevy/crates/bevy_dev_tools |
| bevy_dylib | 0.20.0-dev | engine/bevy/crates/bevy_dylib |
| bevy_enhanced_input | 0.27.2 | crates.io |
| bevy_enhanced_input_macros | 0.27.0 | crates.io |
| bevy_feathers | 0.20.0-dev | engine/bevy/crates/bevy_feathers |
| bevy_heavy | 0.6.0 | crates.io |
| bevy_remote | 0.20.0-dev | engine/bevy/crates/bevy_remote |
| bevy_transform_interpolation | 0.6.0 | crates.io |
| cast | 0.3.0 | crates.io |
| clap | 4.6.10 | crates.io |
| clap_builder | 4.6.10 | crates.io |
| clap_lex | 1.1.2 | crates.io |
| cmake | 0.1.58 | crates.io |
| core-foundation | 0.10.1 | crates.io |
| core-foundation | 0.9.4 | crates.io |
| core-foundation-sys | 0.8.7 | crates.io |
| core-graphics | 0.23.2 | crates.io |
| core-graphics-types | 0.1.3 | crates.io |
| critical-section | 1.2.0 | crates.io |
| data-url | 0.3.2 | crates.io |
| der-parser | 10.0.0 | crates.io |
| deranged | 0.5.9 | crates.io |
| dyn-clone | 1.0.20 | crates.io |
| dyn-hash | 1.0.0 | crates.io |
| embedded-io | 0.4.0 | crates.io |
| embedded-io | 0.6.1 | crates.io |
| enumn | 0.1.14 | crates.io |
| errno | 0.3.15 | crates.io |
| form_urlencoded | 1.2.3 | crates.io |
| futures-executor | 0.3.34 | crates.io |
| glam | 0.30.10 | crates.io |
| glam | 0.31.1 | crates.io |
| glam | 0.32.1 | crates.io |
| glam | 0.34.4 | crates.io |
| glam_matrix_extras | 0.4.0 | crates.io |
| gloo-timers | 0.3.0 | crates.io |
| heapless | 0.9.4 | crates.io |
| hermit-abi | 0.5.3 | crates.io |
| http | 1.6.0 | crates.io |
| httparse | 1.10.1 | crates.io |
| httpdate | 1.0.4 | crates.io |
| iana-time-zone | 0.1.65 | crates.io |
| iana-time-zone-haiku | 0.1.2 | crates.io |
| idna | 1.1.0 | crates.io |
| jni | 0.22.5 | crates.io |
| jni-macros | 0.22.5 | crates.io |
| jni-sys | 0.3.1 | crates.io |
| jni-sys | 0.4.1 | crates.io |
| jni-sys-macros | 0.4.1 | crates.io |
| js-sys | 0.3.108 | crates.io |
| leafwing-input-manager | 0.22.0 | crates.io |
| leafwing_input_manager_macros | 0.17.0 | crates.io |
| lightyear_aeronet | 0.31.0 | engine/lightyear/crates/io/aeronet |
| lightyear_avian2d | 0.31.0 | engine/lightyear/crates/integration/avian2d |
| lightyear_avian3d | 0.31.0 | engine/lightyear/crates/integration/avian3d |
| lightyear_deterministic_replication | 0.31.0 | engine/lightyear/crates/deterministic/deterministic_replication |
| lightyear_inputs | 0.31.0 | engine/lightyear/crates/inputs/inputs |
| lightyear_inputs_bei | 0.31.0 | engine/lightyear/crates/inputs/input_bei |
| lightyear_inputs_leafwing | 0.31.0 | engine/lightyear/crates/inputs/inputs_leafwing |
| lightyear_inputs_native | 0.31.0 | engine/lightyear/crates/inputs/inputs_native |
| lightyear_metrics | 0.31.0 | engine/lightyear/crates/tools/metrics |
| lightyear_p2p | 0.31.0 | engine/lightyear/crates/connection/p2p |
| lightyear_raw_connection | 0.31.0 | engine/lightyear/crates/connection/raw_connection |
| lightyear_steam | 0.31.0 | engine/lightyear/crates/connection/steam |
| lightyear_tools | 0.31.0 | engine/lightyear/crates/tools/tools |
| lightyear_web | 0.31.0 | engine/lightyear/crates/platform/web |
| lightyear_websocket | 0.31.0 | engine/lightyear/crates/io/websocket |
| lightyear_webtransport | 0.31.0 | engine/lightyear/crates/io/webtransport |
| memfd | 0.6.6 | crates.io |
| ndk | 0.9.0 | crates.io |
| ndk-context | 0.1.1 | crates.io |
| ndk-sys | 0.6.0+11769913 | crates.io |
| num-conv | 0.2.2 | crates.io |
| num-derive | 0.4.2 | crates.io |
| obvhs | 0.4.0 | crates.io |
| oid-registry | 0.8.1 | crates.io |
| oneshot | 0.1.13 | crates.io |
| openssl-probe | 0.2.2 | crates.io |
| partition | 0.1.2 | crates.io |
| paste | 1.0.15 | crates.io |
| polycool | 0.4.0 | crates.io |
| powerfmt | 0.2.1 | crates.io |
| proc-macro-crate | 3.5.0 | crates.io |
| proc-macro-error-attr3 | 3.2.0 | crates.io |
| proc-macro-error3 | 3.2.0 | crates.io |
| quinn | 0.11.12 | crates.io |
| quinn-proto | 0.11.19 | crates.io |
| quinn-udp | 0.5.16 | crates.io |
| rand_pcg | 0.10.3 | crates.io |
| rand_xoshiro | 0.8.2 | crates.io |
| rapidhash | 4.5.1 | crates.io |
| raw-window-metal | 1.1.0 | crates.io |
| rcgen | 0.14.12 | crates.io |
| regex | 1.13.2 | crates.io |
| roxmltree | 0.21.3 | crates.io |
| rustls-pki-types | 1.16.0 | crates.io |
| security-framework | 3.7.0 | crates.io |
| security-framework-sys | 2.17.0 | crates.io |
| serde_arrays | 0.2.0 | crates.io |
| sha1 | 0.11.0 | crates.io |
| siphasher | 1.0.6 | crates.io |
| sirocco | 0.4.3 | crates.io |
| smol-hyper | 0.1.1 | crates.io |
| socket2 | 0.6.7 | crates.io |
| thiserror | 1.0.69 | crates.io |
| thiserror-impl | 1.0.69 | crates.io |
| time | 0.3.55 | crates.io |
| time-core | 0.1.9 | crates.io |
| time-macros | 0.2.32 | crates.io |
| tokio-rustls | 0.26.6 | crates.io |
| tracing-wasm | 0.2.1 | crates.io |
| ttf-parser | 0.25.1 | crates.io |
| tungstenite | 0.30.0 | crates.io |
| url | 2.5.9 | crates.io |
| wasm-bindgen | 0.2.131 | crates.io |
| wasm-bindgen-futures | 0.4.81 | crates.io |
| wasm-bindgen-macro | 0.2.131 | crates.io |
| wasm-bindgen-macro-support | 0.2.131 | crates.io |
| wasm-bindgen-shared | 0.2.131 | crates.io |
| web-sys | 0.3.108 | crates.io |
| web-task | 1.1.3 | crates.io |
| wgpu-core-deps-apple | 31.0.1 | crates.io |
| wgpu-core-deps-linux-android-bsd | 31.0.1 | crates.io |
| wgpu-core-deps-wasm | 31.0.1 | crates.io |
| windows-link | 0.100.0 | crates.io |
| windows-sys | 0.59.0 | crates.io |
| windows_aarch64_gnullvm | 0.52.6 | crates.io |
| windows_aarch64_msvc | 0.52.6 | crates.io |
| windows_i686_gnu | 0.52.6 | crates.io |
| windows_i686_gnullvm | 0.52.6 | crates.io |
| windows_i686_msvc | 0.52.6 | crates.io |
| windows_x86_64_gnu | 0.52.6 | crates.io |
| windows_x86_64_msvc | 0.52.6 | crates.io |
| wl-clipboard-rs | 0.9.5 | crates.io |
| wtransport | 0.7.2 | crates.io |
| wtransport-proto | 0.7.2 | crates.io |
| x11rb | 0.13.2 | crates.io |
| x11rb-protocol | 0.13.2 | crates.io |
| x509-parser | 0.18.1 | crates.io |
| yasna | 0.6.0 | crates.io |

#### MIT OR Apache-2.0 OR LGPL-2.1-or-later (2)

| Name | Version | Source |
| --- | --- | --- |
| r-efi | 5.3.0 | crates.io |
| r-efi | 7.2.0 | crates.io |

#### MIT OR Apache-2.0 OR Zlib (3)

| Name | Version | Source |
| --- | --- | --- |
| glow | 0.18.0 | crates.io |
| lru-slab | 0.1.3 | crates.io |
| xkeysym | 0.2.1 | crates.io |

#### MIT/Apache-2.0 (20)

| Name | Version | Source |
| --- | --- | --- |
| asn1-rs-impl | 0.2.0 | crates.io |
| bitflags | 1.3.2 | crates.io |
| coreaudio-rs | 0.14.2 | crates.io |
| criterion-plot | 0.5.0 | crates.io |
| downcast-rs | 1.2.1 | crates.io |
| foreign-types | 0.5.0 | crates.io |
| foreign-types-macros | 0.2.4 | crates.io |
| foreign-types-shared | 0.3.1 | crates.io |
| generator | 0.8.17 | crates.io |
| itertools | 0.10.5 | crates.io |
| khronos-egl | 6.0.0 | crates.io |
| minimal-lexical | 0.2.1 | crates.io |
| plain | 0.2.3 | crates.io |
| rusticata-macros | 4.1.0 | crates.io |
| scoped-tls | 1.0.1 | crates.io |
| send_wrapper | 0.6.0 | crates.io |
| tikv-jemalloc-sys | 0.5.4+5.3.0-patched | crates.io |
| tikv-jemallocator | 0.5.4 | crates.io |
| winapi-i686-pc-windows-gnu | 0.4.0 | crates.io |
| winapi-x86_64-pc-windows-gnu | 0.4.0 | crates.io |

#### MPL-2.0 (1)

| Name | Version | Source |
| --- | --- | --- |
| dyn-eq | 0.1.4 | crates.io |

#### Unlicense/MIT (2)

| Name | Version | Source |
| --- | --- | --- |
| same-file | 1.0.6 | crates.io |
| walkdir | 2.5.1 | crates.io |

#### Zlib (3)

| Name | Version | Source |
| --- | --- | --- |
| nanorand | 0.6.1 | crates.io |
| tracing-oslog | 0.3.0 | crates.io |
| zlib-rs | 0.6.10 | crates.io |

#### Zlib OR Apache-2.0 OR MIT (12)

| Name | Version | Source |
| --- | --- | --- |
| dispatch2 | 0.3.1 | crates.io |
| objc2-app-kit | 0.3.2 | crates.io |
| objc2-audio-toolbox | 0.3.2 | crates.io |
| objc2-avf-audio | 0.3.2 | crates.io |
| objc2-core-audio | 0.3.2 | crates.io |
| objc2-core-audio-types | 0.3.2 | crates.io |
| objc2-core-foundation | 0.3.2 | crates.io |
| objc2-core-graphics | 0.3.2 | crates.io |
| objc2-io-kit | 0.3.2 | crates.io |
| objc2-io-surface | 0.3.2 | crates.io |
| objc2-metal | 0.3.2 | crates.io |
| objc2-quartz-core | 0.3.2 | crates.io |
<!-- end:rust -->

## Code inside the built website

The site the build writes contains code from the packages below.
[website-bundle.txt](LICENSES/third-party/website-bundle.txt) holds their
license texts, read from the packages at the locked versions. Ship it with the
site. The list was read from one built site, so a build that uses more features
can include more. The package list further down covers everything installed.

Downloads were checked against the integrity value in each lockfile. Pagefind's
own lockfiles were read at commit
`860a4ea87e7a52379520f9eaefd0f8a6b23eb462` (release 1.6.0).

| npm package | Version | License | Locked in |
| --- | --- | --- | --- |
| `astro` | 7.5.4 | MIT | website/package-lock.json |
| `@astrojs/starlight` | 0.43.4 | MIT | website/package-lock.json |
| `@expressive-code/core` | 0.44.4 | MIT | website/package-lock.json |
| `@expressive-code/plugin-frames` | 0.44.4 | MIT | website/package-lock.json |
| `@expressive-code/plugin-shiki` | 0.44.4 | MIT | website/package-lock.json |
| `@expressive-code/plugin-text-markers` | 0.44.4 | MIT | website/package-lock.json |
| `tailwindcss` | 4.3.5 | MIT | website/package-lock.json |
| `pagefind` | 1.6.0 | MIT | website/package-lock.json |
| `@pagefind/default-ui` | 1.6.0 | MIT | website/package-lock.json |
| `svelte` | 4.2.20 | MIT | Pagefind pagefind_ui/default/package-lock.json |
| `bcp-47` | 2.1.2 | MIT | Pagefind pagefind_ui/default/package-lock.json |
| `is-alphabetical` | 2.0.1 | MIT | Pagefind pagefind_ui/default/package-lock.json |
| `is-alphanumerical` | 2.0.1 | MIT | Pagefind pagefind_ui/default/package-lock.json |
| `is-decimal` | 2.0.1 | MIT | Pagefind pagefind_ui/default/package-lock.json |
| `adequate-little-templates` | 1.0.2 | MIT | Pagefind pagefind_ui/component/package-lock.json |
| `mark.js` | 8.11.1 | MIT | Pagefind pagefind_web_js/package-lock.json |

Starlight also carries the Night Owl colour themes by Sarah Drasner (MIT).

Pagefind's WebAssembly files are built from these crates, listed in
`pagefind_web/Cargo.lock` and checked against its checksums. The list includes
build-time macro crates:
`bit-set` 0.11.1 (Apache-2.0 OR MIT), `bit-vec` 0.10.1 (Apache-2.0 OR MIT), `borsh` 1.7.0 (MIT OR Apache-2.0), `borsh-derive` 1.7.0 (Apache-2.0), `bumpalo` 3.20.2 (MIT OR Apache-2.0), `bytes` 1.12.1 (MIT), `cfg-if` 1.0.4 (MIT OR Apache-2.0), `cfg_aliases` 0.2.1 (MIT), `equivalent` 1.0.2 (Apache-2.0 OR MIT), `hashbrown` 0.17.1 (MIT OR Apache-2.0), `hifijson` 0.5.0 (MIT), `indexmap` 2.14.0 (Apache-2.0 OR MIT), `memchr` 2.8.3 (Unlicense OR MIT), `minicbor` 2.3.1 (BlueOak-1.0.0), `once_cell` 1.21.4 (MIT OR Apache-2.0), `pagefind_stem` 1.0.0 (MIT), `proc-macro-crate` 3.5.0 (MIT OR Apache-2.0), `proc-macro2` 1.0.106 (MIT OR Apache-2.0), `quote` 1.0.45 (MIT OR Apache-2.0), `rustversion` 1.0.22 (MIT OR Apache-2.0), `serde` 1.0.228 (MIT OR Apache-2.0), `serde_core` 1.0.228 (MIT OR Apache-2.0), `serde_derive` 1.0.228 (MIT OR Apache-2.0), `syn` 2.0.117 (MIT OR Apache-2.0), `syn` 3.0.5 (MIT OR Apache-2.0), `toml_datetime` 1.1.1+spec-1.1.0 (MIT OR Apache-2.0), `toml_edit` 0.25.12+spec-1.1.0 (MIT OR Apache-2.0), `toml_parser` 1.1.2+spec-1.1.0 (MIT OR Apache-2.0), `unicode-ident` 1.0.24 ((MIT OR Apache-2.0) AND Unicode-3.0), `wasm-bindgen` 0.2.129 (MIT OR Apache-2.0), `wasm-bindgen-macro` 0.2.129 (MIT OR Apache-2.0), `wasm-bindgen-macro-support` 0.2.129 (MIT OR Apache-2.0), `wasm-bindgen-shared` 0.2.129 (MIT OR Apache-2.0), `winnow` 1.0.3 (MIT), `write-json` 0.1.4 (MIT OR Apache-2.0).

Not confirmed: `hifijson` and `pagefind_stem` ship no license file, only the
license named in their manifest. `pagefind_stem` is built from Snowball stemming
algorithms, whose terms were not collected.

## Website packages

Every package in [the website lockfile](website/package-lock.json). They are
downloaded from npm and are not stored in this repository.

<!-- begin:website -->
432 packages.

### 0BSD (2)

| Name | Version | Source |
| --- | --- | --- |
| tslib | 2.8.1 | bundled in a parent package |
| tslib | 2.9.1 | npm |

### Apache-2.0 (38)

| Name | Version | Source |
| --- | --- | --- |
| @img/sharp-darwin-arm64 | 0.35.6 | npm |
| @img/sharp-darwin-x64 | 0.35.6 | npm |
| @img/sharp-freebsd-wasm32 | 0.35.6 | npm |
| @img/sharp-linux-arm | 0.35.6 | npm |
| @img/sharp-linux-arm64 | 0.35.6 | npm |
| @img/sharp-linux-ppc64 | 0.35.6 | npm |
| @img/sharp-linux-riscv64 | 0.35.6 | npm |
| @img/sharp-linux-s390x | 0.35.6 | npm |
| @img/sharp-linux-x64 | 0.35.6 | npm |
| @img/sharp-linuxmusl-arm64 | 0.35.6 | npm |
| @img/sharp-linuxmusl-x64 | 0.35.6 | npm |
| @img/sharp-webcontainers-wasm32 | 0.35.6 | npm |
| @typescript/typescript-aix-ppc64 | 7.1.2 | npm |
| @typescript/typescript-android-arm64 | 7.1.2 | npm |
| @typescript/typescript-darwin-arm64 | 7.1.2 | npm |
| @typescript/typescript-darwin-x64 | 7.1.2 | npm |
| @typescript/typescript-freebsd-arm64 | 7.1.2 | npm |
| @typescript/typescript-freebsd-x64 | 7.1.2 | npm |
| @typescript/typescript-linux-arm | 7.1.2 | npm |
| @typescript/typescript-linux-arm64 | 7.1.2 | npm |
| @typescript/typescript-linux-loong64 | 7.1.2 | npm |
| @typescript/typescript-linux-mips64el | 7.1.2 | npm |
| @typescript/typescript-linux-ppc64 | 7.1.2 | npm |
| @typescript/typescript-linux-riscv64 | 7.1.2 | npm |
| @typescript/typescript-linux-s390x | 7.1.2 | npm |
| @typescript/typescript-linux-x64 | 7.1.2 | npm |
| @typescript/typescript-netbsd-arm64 | 7.1.2 | npm |
| @typescript/typescript-netbsd-x64 | 7.1.2 | npm |
| @typescript/typescript-openbsd-arm64 | 7.1.2 | npm |
| @typescript/typescript-openbsd-x64 | 7.1.2 | npm |
| @typescript/typescript-sunos-x64 | 7.1.2 | npm |
| @typescript/typescript-win32-arm64 | 7.1.2 | npm |
| @typescript/typescript-win32-x64 | 7.1.2 | npm |
| aria-query | 5.3.2 | npm |
| axobject-query | 4.1.0 | npm |
| detect-libc | 2.1.2 | npm |
| sharp | 0.35.6 | npm |
| typescript | 7.1.2 | npm |

### Apache-2.0 AND LGPL-3.0-or-later (3)

| Name | Version | Source |
| --- | --- | --- |
| @img/sharp-win32-arm64 | 0.35.6 | npm |
| @img/sharp-win32-ia32 | 0.35.6 | npm |
| @img/sharp-win32-x64 | 0.35.6 | npm |

### Apache-2.0 AND LGPL-3.0-or-later AND MIT (1)

| Name | Version | Source |
| --- | --- | --- |
| @img/sharp-wasm32 | 0.35.6 | npm |

### BSD-2-Clause (8)

| Name | Version | Source |
| --- | --- | --- |
| css-select | 6.0.0 | npm |
| css-what | 7.0.0 | npm |
| domelementtype | 2.3.0 | npm |
| domhandler | 5.0.3 | npm |
| domutils | 3.2.2 | npm |
| entities | 4.5.0 | npm |
| http-cache-semantics | 4.3.0 | npm |
| nth-check | 2.1.1 | npm |

### BSD-3-Clause (3)

| Name | Version | Source |
| --- | --- | --- |
| diff | 9.0.0 | npm |
| smol-toml | 1.9.1 | npm |
| source-map-js | 1.3.0 | npm |

### BlueOak-1.0.0 (5)

| Name | Version | Source |
| --- | --- | --- |
| common-ancestor-path | 2.0.0 | npm |
| graceful-fs | 4.2.12 | npm |
| lru-cache | 11.6.8 | npm |
| sax | 1.6.1 | npm |
| sax | 1.8.1 | npm |

### CC0-1.0 (2)

| Name | Version | Source |
| --- | --- | --- |
| mdn-data | 2.0.28 | npm |
| mdn-data | 2.27.1 | npm |

### ISC (8)

| Name | Version | Source |
| --- | --- | --- |
| @ungap/structured-clone | 1.4.1 | npm |
| anymatch | 3.1.3 | npm |
| boolbase | 1.0.0 | npm |
| github-slugger | 2.0.0 | npm |
| piccolore | 0.1.3 | npm |
| picocolors | 1.1.1 | npm |
| semver | 7.8.6 | npm |
| yaml | 2.9.1 | npm |

### LGPL-3.0-or-later (10)

| Name | Version | Source |
| --- | --- | --- |
| @img/sharp-libvips-darwin-arm64 | 1.3.5 | npm |
| @img/sharp-libvips-darwin-x64 | 1.3.5 | npm |
| @img/sharp-libvips-linux-arm | 1.3.5 | npm |
| @img/sharp-libvips-linux-arm64 | 1.3.5 | npm |
| @img/sharp-libvips-linux-ppc64 | 1.3.5 | npm |
| @img/sharp-libvips-linux-riscv64 | 1.3.5 | npm |
| @img/sharp-libvips-linux-s390x | 1.3.5 | npm |
| @img/sharp-libvips-linux-x64 | 1.3.5 | npm |
| @img/sharp-libvips-linuxmusl-arm64 | 1.3.5 | npm |
| @img/sharp-libvips-linuxmusl-x64 | 1.3.5 | npm |

### MIT (340)

| Name | Version | Source |
| --- | --- | --- |
| @astrojs/compiler-binding | 0.6.0 | npm |
| @astrojs/compiler-binding-android-arm64 | 0.6.0 | npm |
| @astrojs/compiler-binding-darwin-arm64 | 0.6.0 | npm |
| @astrojs/compiler-binding-darwin-x64 | 0.6.0 | npm |
| @astrojs/compiler-binding-linux-arm64-gnu | 0.6.0 | npm |
| @astrojs/compiler-binding-linux-arm64-musl | 0.6.0 | npm |
| @astrojs/compiler-binding-linux-x64-gnu | 0.6.0 | npm |
| @astrojs/compiler-binding-linux-x64-musl | 0.6.0 | npm |
| @astrojs/compiler-binding-wasm32-wasi | 0.6.0 | npm |
| @astrojs/compiler-binding-win32-arm64-msvc | 0.6.0 | npm |
| @astrojs/compiler-binding-win32-x64-msvc | 0.6.0 | npm |
| @astrojs/compiler-rs | 0.6.0 | npm |
| @astrojs/internal-helpers | 0.13.3 | npm |
| @astrojs/internal-helpers | 0.14.1 | npm |
| @astrojs/markdown-satteri | 0.4.10 | npm |
| @astrojs/markdown-satteri | 0.5.1 | npm |
| @astrojs/mdx | 8.2.1 | npm |
| @astrojs/prism | 4.1.2 | npm |
| @astrojs/runtime | 0.1.6 | npm |
| @astrojs/sitemap | 3.7.8 | npm |
| @astrojs/starlight | 0.43.4 | npm |
| @astrojs/telemetry | 3.4.2 | npm |
| @astrojs/vite-plugin-astro | 0.1.9 | npm |
| @babel/helper-string-parser | 7.29.20 | npm |
| @babel/helper-validator-identifier | 7.29.20 | npm |
| @babel/parser | 7.29.21 | npm |
| @babel/types | 7.29.20 | npm |
| @bruits/satteri-android-arm64 | 0.11.7 | npm |
| @bruits/satteri-darwin-arm64 | 0.10.5 | npm |
| @bruits/satteri-darwin-arm64 | 0.11.7 | npm |
| @bruits/satteri-darwin-x64 | 0.10.5 | npm |
| @bruits/satteri-darwin-x64 | 0.11.7 | npm |
| @bruits/satteri-freebsd-x64 | 0.11.7 | npm |
| @bruits/satteri-linux-arm64-gnu | 0.10.5 | npm |
| @bruits/satteri-linux-arm64-gnu | 0.11.7 | npm |
| @bruits/satteri-linux-arm64-musl | 0.10.5 | npm |
| @bruits/satteri-linux-arm64-musl | 0.11.7 | npm |
| @bruits/satteri-linux-x64-gnu | 0.10.5 | npm |
| @bruits/satteri-linux-x64-gnu | 0.11.7 | npm |
| @bruits/satteri-linux-x64-musl | 0.10.5 | npm |
| @bruits/satteri-linux-x64-musl | 0.11.7 | npm |
| @bruits/satteri-wasm32-wasi | 0.10.5 | npm |
| @bruits/satteri-wasm32-wasi | 0.11.7 | npm |
| @bruits/satteri-win32-arm64-msvc | 0.10.5 | npm |
| @bruits/satteri-win32-arm64-msvc | 0.11.7 | npm |
| @bruits/satteri-win32-x64-msvc | 0.10.5 | npm |
| @bruits/satteri-win32-x64-msvc | 0.11.7 | npm |
| @capsizecss/unpack | 4.0.1 | npm |
| @clack/core | 1.6.1 | npm |
| @clack/prompts | 1.9.1 | npm |
| @ctrl/tinycolor | 4.3.3 | npm |
| @emnapi/core | 1.11.1 | npm |
| @emnapi/core | 1.11.3 | bundled in a parent package |
| @emnapi/core | 2.0.0-beta.3 | npm |
| @emnapi/runtime | 1.11.1 | npm |
| @emnapi/runtime | 1.11.3 | npm, bundled in a parent package |
| @emnapi/runtime | 2.0.0-beta.3 | npm |
| @emnapi/wasi-threads | 1.2.2 | npm |
| @emnapi/wasi-threads | 1.2.3 | bundled in a parent package |
| @emnapi/wasi-threads | 2.2.0 | npm |
| @expressive-code/core | 0.44.4 | npm |
| @expressive-code/plugin-frames | 0.44.4 | npm |
| @expressive-code/plugin-shiki | 0.44.4 | npm |
| @expressive-code/plugin-text-markers | 0.44.4 | npm |
| @img/colour | 1.1.0 | npm |
| @jridgewell/gen-mapping | 0.3.13 | npm |
| @jridgewell/remapping | 2.3.5 | npm |
| @jridgewell/resolve-uri | 3.1.3 | npm |
| @jridgewell/sourcemap-codec | 1.6.0 | npm |
| @jridgewell/trace-mapping | 0.3.31 | npm |
| @napi-rs/wasm-runtime | 1.2.2 | bundled in a parent package |
| @napi-rs/wasm-runtime | 1.3.1 | npm |
| @oslojs/encoding | 1.1.0 | npm |
| @oxc-project/types | 0.163.0 | npm |
| @oxc-project/types | 0.164.0 | npm |
| @pagefind/darwin-arm64 | 1.6.0 | npm |
| @pagefind/darwin-x64 | 1.6.0 | npm |
| @pagefind/default-ui | 1.6.0 | npm |
| @pagefind/freebsd-x64 | 1.6.0 | npm |
| @pagefind/linux-arm64 | 1.6.0 | npm |
| @pagefind/linux-x64 | 1.6.0 | npm |
| @pagefind/windows-arm64 | 1.6.0 | npm |
| @pagefind/windows-x64 | 1.6.0 | npm |
| @rolldown/binding-android-arm-eabi | 1.5.1 | npm |
| @rolldown/binding-android-arm-eabi | 1.6.0 | npm |
| @rolldown/binding-android-arm64 | 1.5.1 | npm |
| @rolldown/binding-android-arm64 | 1.6.0 | npm |
| @rolldown/binding-darwin-arm64 | 1.5.1 | npm |
| @rolldown/binding-darwin-arm64 | 1.6.0 | npm |
| @rolldown/binding-darwin-x64 | 1.5.1 | npm |
| @rolldown/binding-darwin-x64 | 1.6.0 | npm |
| @rolldown/binding-freebsd-x64 | 1.5.1 | npm |
| @rolldown/binding-freebsd-x64 | 1.6.0 | npm |
| @rolldown/binding-linux-arm-gnueabihf | 1.5.1 | npm |
| @rolldown/binding-linux-arm-gnueabihf | 1.6.0 | npm |
| @rolldown/binding-linux-arm64-gnu | 1.5.1 | npm |
| @rolldown/binding-linux-arm64-gnu | 1.6.0 | npm |
| @rolldown/binding-linux-arm64-musl | 1.5.1 | npm |
| @rolldown/binding-linux-arm64-musl | 1.6.0 | npm |
| @rolldown/binding-linux-ppc64-gnu | 1.5.1 | npm |
| @rolldown/binding-linux-ppc64-gnu | 1.6.0 | npm |
| @rolldown/binding-linux-s390x-gnu | 1.5.1 | npm |
| @rolldown/binding-linux-s390x-gnu | 1.6.0 | npm |
| @rolldown/binding-linux-x64-gnu | 1.5.1 | npm |
| @rolldown/binding-linux-x64-gnu | 1.6.0 | npm |
| @rolldown/binding-linux-x64-musl | 1.5.1 | npm |
| @rolldown/binding-linux-x64-musl | 1.6.0 | npm |
| @rolldown/binding-openharmony-arm64 | 1.5.1 | npm |
| @rolldown/binding-openharmony-arm64 | 1.6.0 | npm |
| @rolldown/binding-wasm32-wasi | 1.5.1 | npm |
| @rolldown/binding-wasm32-wasi | 1.6.0 | npm |
| @rolldown/binding-win32-arm64-msvc | 1.5.1 | npm |
| @rolldown/binding-win32-arm64-msvc | 1.6.0 | npm |
| @rolldown/binding-win32-x64-msvc | 1.5.1 | npm |
| @rolldown/binding-win32-x64-msvc | 1.6.0 | npm |
| @rolldown/pluginutils | 1.1.2 | npm |
| @shikijs/core | 4.8.3 | npm |
| @shikijs/engine-javascript | 4.8.3 | npm |
| @shikijs/engine-oniguruma | 4.8.3 | npm |
| @shikijs/langs | 4.8.3 | npm |
| @shikijs/primitive | 4.8.3 | npm |
| @shikijs/themes | 4.8.3 | npm |
| @shikijs/types | 4.8.3 | npm |
| @shikijs/vscode-textmate | 10.1.0 | npm |
| @tailwindcss/node | 4.3.5 | npm |
| @tailwindcss/oxide | 4.3.5 | npm |
| @tailwindcss/oxide-android-arm64 | 4.3.5 | npm |
| @tailwindcss/oxide-darwin-arm64 | 4.3.5 | npm |
| @tailwindcss/oxide-darwin-x64 | 4.3.5 | npm |
| @tailwindcss/oxide-freebsd-x64 | 4.3.5 | npm |
| @tailwindcss/oxide-linux-arm-gnueabihf | 4.3.5 | npm |
| @tailwindcss/oxide-linux-arm64-gnu | 4.3.5 | npm |
| @tailwindcss/oxide-linux-arm64-musl | 4.3.5 | npm |
| @tailwindcss/oxide-linux-x64-gnu | 4.3.5 | npm |
| @tailwindcss/oxide-linux-x64-musl | 4.3.5 | npm |
| @tailwindcss/oxide-wasm32-wasi | 4.3.5 | npm |
| @tailwindcss/oxide-win32-arm64-msvc | 4.3.5 | npm |
| @tailwindcss/oxide-win32-x64-msvc | 4.3.5 | npm |
| @tailwindcss/vite | 4.3.5 | npm |
| @tybys/wasm-util | 0.10.3 | bundled in a parent package |
| @tybys/wasm-util | 0.11.3 | npm |
| @types/debug | 4.1.13 | npm |
| @types/estree | 1.0.11 | npm |
| @types/estree-jsx | 1.0.5 | npm |
| @types/hast | 3.0.5 | npm |
| @types/mdast | 4.0.4 | npm |
| @types/ms | 2.1.0 | npm |
| @types/nlcst | 2.0.3 | npm |
| @types/node | 26.6.12 | npm |
| @types/sax | 1.2.7 | npm |
| @types/unist | 2.0.11 | npm |
| @types/unist | 3.0.3 | npm |
| am-i-vibing | 0.5.0 | npm |
| astro | 7.5.4 | npm |
| astro-expressive-code | 0.44.4 | npm |
| bail | 2.0.2 | npm |
| bcp-47 | 2.1.2 | npm |
| bcp-47-match | 2.0.3 | npm |
| ccount | 2.0.1 | npm |
| character-entities | 2.0.2 | npm |
| character-entities-html4 | 2.1.0 | npm |
| character-entities-legacy | 3.0.0 | npm |
| character-reference-invalid | 2.0.1 | npm |
| chokidar | 5.0.0 | npm |
| ci-info | 4.5.0 | npm |
| clsx | 2.1.1 | npm |
| comma-separated-tokens | 2.0.3 | npm |
| commander | 11.1.0 | npm |
| cookie | 2.0.2 | npm |
| cookie-es | 1.2.3 | npm |
| crossws | 0.3.5 | npm |
| css-selector-parser | 3.3.0 | npm |
| css-tree | 2.2.1 | npm |
| css-tree | 3.2.1 | npm |
| csso | 5.0.5 | npm |
| debug | 4.4.3 | npm |
| decode-named-character-reference | 1.3.0 | npm |
| defu | 6.1.7 | npm |
| dequal | 2.0.3 | npm |
| destr | 2.0.5 | npm |
| devalue | 6.0.4 | npm |
| devlop | 1.1.0 | npm |
| direction | 2.0.1 | npm |
| dom-serializer | 2.0.0 | npm |
| dset | 3.1.4 | npm |
| enhanced-resolve | 5.27.3 | npm |
| es-module-lexer | 3.0.6 | npm |
| esrap | 2.4.2 | npm |
| expressive-code | 0.44.4 | npm |
| extend | 3.0.2 | npm |
| fast-string-truncated-width | 3.0.3 | npm |
| fast-string-width | 3.0.2 | npm |
| fast-wrap-ansi | 0.2.4 | npm |
| fdir | 6.5.0 | npm |
| flattie | 1.1.1 | npm |
| fnv1a-64 | 0.1.2 | npm |
| fontace | 0.4.1 | npm |
| fontkitten | 1.0.3 | npm |
| fsevents | 2.3.3 | npm |
| get-tsconfig | 5.0.0-beta.7 | npm |
| h3 | 1.15.11 | npm |
| hast-util-embedded | 3.0.0 | npm |
| hast-util-format | 1.1.0 | npm |
| hast-util-has-property | 3.0.0 | npm |
| hast-util-is-body-ok-link | 3.0.1 | npm |
| hast-util-is-element | 3.0.0 | npm |
| hast-util-minify-whitespace | 1.0.1 | npm |
| hast-util-parse-selector | 4.0.0 | npm |
| hast-util-phrasing | 3.0.1 | npm |
| hast-util-select | 6.0.5 | npm |
| hast-util-to-html | 9.0.7 | npm |
| hast-util-to-string | 3.0.1 | npm |
| hast-util-to-text | 4.0.5 | npm |
| hast-util-whitespace | 3.0.0 | npm |
| hastscript | 9.0.3 | npm |
| html-escaper | 3.0.3 | npm |
| html-void-elements | 3.0.0 | npm |
| html-whitespace-sensitive-tag-names | 3.0.1 | npm |
| i18next | 27.2.17 | npm |
| iron-webcrypto | 1.2.3 | npm |
| is-alphabetical | 2.0.1 | npm |
| is-alphanumerical | 2.0.1 | npm |
| is-decimal | 2.0.1 | npm |
| is-docker | 4.0.0 | npm |
| is-hexadecimal | 2.0.1 | npm |
| is-plain-obj | 4.1.0 | npm |
| jiti | 2.7.0 | npm |
| jsonc-parser | 3.3.1 | npm |
| klona | 2.0.6 | npm |
| longest-streak | 3.1.0 | npm |
| magic-string | 1.5.4 | npm |
| magicast | 0.5.5 | npm |
| mdast-util-directive | 3.2.1 | npm |
| mdast-util-from-markdown | 2.1.0 | npm |
| mdast-util-phrasing | 4.1.0 | npm |
| mdast-util-to-hast | 13.2.2 | npm |
| mdast-util-to-markdown | 2.2.6 | npm |
| mdast-util-to-string | 4.0.0 | npm |
| micromark | 4.0.3 | npm |
| micromark-core-commonmark | 2.0.4 | npm |
| micromark-extension-directive | 4.0.0 | npm |
| micromark-factory-destination | 2.0.1 | npm |
| micromark-factory-label | 2.0.1 | npm |
| micromark-factory-space | 2.1.0 | npm |
| micromark-factory-title | 2.0.1 | npm |
| micromark-factory-whitespace | 2.0.1 | npm |
| micromark-util-character | 2.1.1 | npm |
| micromark-util-chunked | 2.0.1 | npm |
| micromark-util-classify-character | 2.0.1 | npm |
| micromark-util-combine-extensions | 2.0.1 | npm |
| micromark-util-decode-numeric-character-reference | 2.0.2 | npm |
| micromark-util-decode-string | 2.0.1 | npm |
| micromark-util-edit-map | 1.0.0 | npm |
| micromark-util-encode | 2.0.1 | npm |
| micromark-util-html-tag-name | 2.0.1 | npm |
| micromark-util-normalize-identifier | 2.0.1 | npm |
| micromark-util-resolve-all | 2.0.1 | npm |
| micromark-util-sanitize-uri | 2.0.1 | npm |
| micromark-util-subtokenize | 2.1.0 | npm |
| micromark-util-symbol | 2.0.1 | npm |
| micromark-util-types | 2.0.3 | npm |
| mri | 1.2.0 | npm |
| mrmime | 2.0.1 | npm |
| ms | 2.1.3 | npm |
| nanoid | 3.3.20 | npm |
| napi-windows-process-start-time | 0.1.0 | npm |
| neotraverse | 1.0.2 | npm |
| nlcst-to-string | 4.0.0 | npm |
| node-fetch-native | 1.6.7 | npm |
| node-mock-http | 1.0.5 | npm |
| normalize-path | 3.0.0 | npm |
| obug | 3.0.0 | npm |
| ofetch | 1.5.1 | npm |
| oniguruma-parser | 0.12.2 | npm |
| oniguruma-to-es | 4.3.6 | npm |
| p-limit | 7.3.3 | npm |
| p-queue | 10.0.0 | npm |
| package-manager-detector | 1.11.0 | npm |
| pagefind | 1.6.0 | npm |
| parse-entities | 4.0.2 | npm |
| picomatch | 2.3.2 | npm |
| picomatch | 4.0.7 | npm |
| postcss | 8.5.35 | npm |
| postcss-nested | 7.0.2 | npm |
| postcss-selector-parser | 7.2.1 | npm |
| prismjs | 1.30.0 | npm |
| process-ancestry | 0.1.0 | npm |
| property-information | 7.2.0 | npm |
| radix3 | 1.1.2 | npm |
| readdirp | 5.1.1 | npm |
| regex | 6.1.0 | npm |
| regex-recursion | 6.0.2 | npm |
| regex-utilities | 2.3.0 | npm |
| rehype-expressive-code | 0.44.4 | npm |
| remark-directive | 4.0.0 | npm |
| resolve-pkg-maps | 1.0.0 | npm |
| retext-smartypants | 6.2.0 | npm |
| rolldown | 1.5.1 | npm |
| rolldown | 1.6.0 | npm |
| satteri | 0.10.5 | npm |
| satteri | 0.11.7 | npm |
| shiki | 4.8.3 | npm |
| sisteransi | 2.0.1 | npm |
| sitemap | 10.0.0 | npm |
| space-separated-tokens | 2.0.2 | npm |
| stringify-entities | 4.0.5 | npm |
| svgo | 4.1.0 | npm |
| tailwindcss | 4.3.5 | npm |
| tapable | 2.3.6 | npm |
| tiny-inflate | 1.0.3 | npm |
| tinyclip | 1.0.4 | npm |
| tinyexec | 1.6.0 | npm |
| tinyglobby | 0.2.17 | npm |
| tinyps | 0.5.2 | npm |
| trim-lines | 3.0.1 | npm |
| trough | 2.2.0 | npm |
| ufo | 1.6.4 | npm |
| ultrahtml | 1.7.0 | npm |
| uncrypto | 0.1.3 | npm |
| undici | 8.14.1 | npm |
| undici-types | 8.9.0 | npm |
| unified | 11.0.5 | npm |
| unifont | 1.1.0 | npm |
| unist-util-is | 6.0.1 | npm |
| unist-util-position | 5.0.0 | npm |
| unist-util-stringify-position | 4.0.0 | npm |
| unist-util-visit | 5.2.0 | npm |
| unist-util-visit-parents | 6.1.0 | npm |
| unstorage | 1.17.6 | npm |
| url-extras | 0.1.0 | npm |
| util-deprecate | 1.0.2 | npm |
| verkit | 0.5.0 | npm |
| vfile | 6.0.3 | npm |
| vfile-message | 4.0.4 | npm |
| vite | 8.4.6 | npm |
| vitefu | 1.1.4 | npm |
| xxhash-wasm | 1.1.0 | npm |
| yocto-queue | 1.2.2 | npm |
| zod | 4.6.7 | npm |
| zwitch | 2.0.4 | npm |

### MPL-2.0 (12)

| Name | Version | Source |
| --- | --- | --- |
| lightningcss | 1.33.0 | npm |
| lightningcss-android-arm64 | 1.33.0 | npm |
| lightningcss-darwin-arm64 | 1.33.0 | npm |
| lightningcss-darwin-x64 | 1.33.0 | npm |
| lightningcss-freebsd-x64 | 1.33.0 | npm |
| lightningcss-linux-arm-gnueabihf | 1.33.0 | npm |
| lightningcss-linux-arm64-gnu | 1.33.0 | npm |
| lightningcss-linux-arm64-musl | 1.33.0 | npm |
| lightningcss-linux-x64-gnu | 1.33.0 | npm |
| lightningcss-linux-x64-musl | 1.33.0 | npm |
| lightningcss-win32-arm64-msvc | 1.33.0 | npm |
| lightningcss-win32-x64-msvc | 1.33.0 | npm |
<!-- end:website -->

## Open items

These need an answer before a release, and some before the source is public.
Nothing was removed.

1. **Assets with no license statement** (137 engine files, among them models, sounds, textures, lookup tables compiled into Bevy
   and three physics engine wasm files).
   [Each path and what upstream says about it](LICENSES/third-party/unlicensed-assets.md).
2. **Logos.** Those under `bevy/assets/branding` and the `rapier-logo*` files in
   `rapier/assets` are upstream's marks. `croquet_logo.png`,
   `logo_resolution_games.png` and the `fragcolor_logo*` files under
   `rapier/website/static/img` are other
   companies' marks. A code license grants no trademark right.
3. **Test key.** `engine/lightyear/certificates/key.pem` is an upstream private
   test key and becomes public with the repository.
4. **Copyleft.** MPL-2.0: the Rust packages `option-ext`, in the Windows build,
   and `dyn-eq`, outside it, and `lightningcss` in the website tools.
   `rapier/src/data/arena.rs` says it is adapted from the MPL-2.0
   `generational-arena` crate while Rapier ships it under Apache-2.0.
   `bevy/examples/mobile/build_rust_deps.sh` says it is based on a script
   from the MPL-2.0 `glean` project.
   LGPL-3.0-or-later: the `@img/sharp-libvips-*`, `@img/sharp-win32-*` and
   `@img/sharp-wasm32` packages used while building the website. None is stored
   here. Shipping them brings their source obligations.
5. **EGP-Wasm** is an earlier project by the WRECKSHOP owner under the same
   licenses. The adapters and .NET packing files taken from it are published here
   under the WRECKSHOP licenses.
6. **Host binaries.** A distributed build needs
   [rust-crates.txt](LICENSES/third-party/rust-crates.txt), the engine licenses,
   the texts for adapted code that ships in it, the notices of any native library
   inside a crate and the
   [Rust standard library notices](LICENSES/third-party/rust/COPYRIGHT-library.html).
   It also needs the license texts of the C runtime linked into it, MinGW-w64
   today or LLVM after the planned move. The MinGW-w64 texts are not collected
   here. A distributed website
   needs [website-bundle.txt](LICENSES/third-party/website-bundle.txt), which
   holds the license texts of the code it includes.
7. **Crates without a license file.** Some crates.io packages ship only a
   license name. [rust-crates.txt](LICENSES/third-party/rust-crates.txt) lists
   them at the top. Their copyright lines and texts are not collected.
