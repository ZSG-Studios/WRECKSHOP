# Shader Packs review

[Review index and method](README.md) · [Plan](../README.md) · [Source record](../audit.md#source-record)

Source `EGP-Shader-Packs.md` at Git blob `fa95bf79f3fadf613ce2c0371ed344b7368a3423`. The 302 original lines include 183 content lines. Each decision below adds detail to the linked section. Headings preserve the source topic for navigation. They carry no approval of the old design.

## S1 · EGP · Slang shader packs and renderer conversion

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 3 | History | Draft 11 records the December 2026 shader inventory and proposed checks. No WRECKSHOP GPU run follows from it. | [Source record](../audit.md#source-record) |
| 5 | History | Read this alongside the master, technical and embedded inventory decisions. | [Source record](../audit.md#source-record) |
| 7 | Adapt | Use WESL for creator source and Bevy's renderer for native-resolution output. Keep six families, grouping sky and fog together, with native device qualification and no frame synthesis. Retire the Slang, Forward+, Vulkan-only, single internal language and no-wgpu assumptions. Leave upstream Bevy shaders intact. | [Shader assets](../editor.md#shader-assets) · [Graphics](../acceptance.md#graphics) |
| 9 | Adapt | Expose only typed material, pass and small result requests to Wasm. Inspect the separate WESL asset bundle before activation. No executable shader carrier is needed. | [Shader assets](../editor.md#shader-assets) |

## S11 · 1 · What ships

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 15 | Adapt | Trusted renderer and editor shaders may be prepared offline. Audit their versioned entries, layouts, variants, final program identity and installed origin independently of publisher inputs. | [Pipeline checks](../editor.md#pipeline-checks) |
| 16 | Adapt | Sign source, imports and an index as package assets alongside a separately verified gameplay module. Load the source without instantiating the guest. | [Shader assets](../editor.md#shader-assets) |
| 17 | Keep | Allow a shader-only signed payload with identical admission and cache rules, without an empty Wasm file. | [Shader assets](../editor.md#shader-assets) |
| 18 | Keep | Require exact public provider release, shader ID, layout version and preset. No implicit copies or file access. | [Resolution and permissions](../packages.md#resolution-and-permissions) · [Shader assets](../editor.md#shader-assets) |
| 20 | Adapt | Keep gameplay sources and symbols optional. Require readable WESL, a closed licensed source graph and pinned engine modules. Exclude remote and machine-local inputs, supplied binaries, caches and compiler extensions. Rebuild using stock tools without author plugins. | [Shader assets](../editor.md#shader-assets) |
| 22 | Adapt | Pair a client highlight shader with cooked texture and typed parameters. Deliver the public client asset independently even for private server gameplay. Keep private modules server-side. | [Shader assets](../editor.md#shader-assets) · [One package model](../packages.md#one-package-model) |

### S24 · Proposed source envelope

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 26 | Retire | Retire the egp.slang.v1 section. Require a unique declared asset per shader, hash final packaged bytes and repeat validation after toolchain changes. | [Shader assets](../editor.md#shader-assets) |
| 28 | Adapt | Keep shared runtime, private payload and WESL identities independent. Changing one addon shader must leave a second addon's cache and the pinned .NET, Luau or JS runtime alone. Drop data-only Wasm carriers. | [Shader assets](../editor.md#shader-assets) · [Guest toolchains](../libraries.md#guest-toolchains) |
| 32 | Keep | Version the asset index and bound byte counts, records, nesting and lengths before allocation. Reject overlapping, ambiguous or excess ranges. | [Pipeline checks](../editor.md#pipeline-checks) |
| 33 | Keep | Give source files unique logical IDs, normalized relative names, UTF-8 bytes, exact lengths and digests. Reject aliases, links, escaping paths and ambient lookup. | [Pipeline checks](../editor.md#pipeline-checks) |
| 34 | Keep | Declare package-scoped shader identity, family, stage entries, variants, capability class, layout and target features. | [Pipeline checks](../editor.md#pipeline-checks) |
| 35 | Keep | Resolve transitive local IDs, approved engine versions and exact public import digests. Reject missing, cyclic, ambiguous and undeclared imports. | [Pipeline checks](../editor.md#pipeline-checks) |
| 36 | Keep | Type defaults, ranges, formats, dimensions, access, sampling, attachment ownership, ordering, dispatch limits, slot and optional result schema. | [Pipeline checks](../editor.md#pipeline-checks) |
| 37 | Adapt | Bind source and complete artifact digests outside the payload to avoid self-reference. Track gameplay independently. | [Pipeline checks](../editor.md#pipeline-checks) |
| 39 | Adapt | Reject ambiguous, missing, undeclared or malformed shader assets even with valid gameplay. Inspect without guest execution or hooks. Check unrelated module sections and imports separately under Wasm policy. | [Pipeline checks](../editor.md#pipeline-checks) |

## S41 · 2 · What creators can express

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 43 | Keep | Publish typed resource and effect slots. Allow ordered, authorized visibility and HUD replacements with conflict and support notices under experience and server ceilings. Keep events and hidden state separate. | [Shader assets](../editor.md#shader-assets) · [Resolution and permissions](../packages.md#resolution-and-permissions) |
| 47 | Adapt | Check deformation, lighting, decals, transparency, depth and shadows against owned instances, vertex layout, bounds and draw limits. Compare gate and drone poses. | [Pipeline checks](../editor.md#pipeline-checks) |
| 48 | Adapt | Verify clipping, color and ownership for menus, masks, HUD and world panels. Only the winning effect draws. Its provider gains no input rights. | [Pipeline checks](../editor.md#pipeline-checks) |
| 49 | Keep | Bound sky, fog and weather surfaces, volumes, samples, updates and memory. Measure stable lighting across transitions. | [Pipeline checks](../editor.md#pipeline-checks) |
| 50 | Keep | Cap particle spawning, emitter capacity, trails, collision effects, dispatch, memory and indirect draws. Visual results cannot change authoritative physics. | [Pipeline checks](../editor.md#pipeline-checks) |
| 51 | Keep | Declare post-process color, depth, motion and history inputs per view. Deny cycles, hidden surfaces, cross-view leaks and lower-resolution reconstruction. | [Pipeline checks](../editor.md#pipeline-checks) |
| 52 | Keep | Use typed compute buffers and asynchronous bounded results. Check every accessible resource, workgroup size, dispatch limit, cancellation and exhaustion. | [Pipeline checks](../editor.md#pipeline-checks) |
| 54 | Keep | Reject unsupported required effects at native scene size. Smaller effect targets cannot replace the main scene or synthesize output frames. | [Visual quality](../editor.md#visual-quality) · [Pipeline checks](../editor.md#pipeline-checks) |

## S56 · 3 · Admission from source to device

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 58 | Adapt | Bind package, layouts, assets, slots, variants and aggregate cost to the effective device policy. Headless verifies contracts. Each graphical client qualifies its own pipelines without requiring identical driver caches. | [Pipeline checks](../editor.md#pipeline-checks) · [Updates and join](../packages.md#updates-and-join) |
| 59 | Adapt | Require an isolated, bounded source-only environment for preview, thumbnail, cook and launch with pinned inputs and package-local scratch. No ambient services, host access or scripts. Block if the boundary is unavailable. | [Pipeline checks](../editor.md#pipeline-checks) |
| 60 | Adapt | Qualify the WESL-to-Bevy tool set together. The host selects profile, entry, flags and specializations. Bound import expansion, variants, memory, elapsed time, CPU, messages and output. Drop Slang-specific switches and fallback compilers. | [Pipeline checks](../editor.md#pipeline-checks) |
| 61 | Adapt | Require independent validation bound to the final program, target, policy and toolchain. Match entries, stage interfaces, layouts, resources, constants and workgroups. Recheck after changes. Compilation alone cannot admit a shader. | [Pipeline checks](../editor.md#pipeline-checks) |
| 62 | Keep | Require established work and resource limits on every path after specialization, authorized indexing and device protections. Reject unknown effects, unbounded expansion and undeclared or unrestricted access. | [Pipeline checks](../editor.md#pipeline-checks) |
| 63 | Adapt | Let Bevy's renderer own views, attachments, transitions and synchronization. Verify initialization, aliases, histories, hazards and total reservations. Isolate transient reuse, double-buffer prior frames, reject cycles and keep compilation separate. | [Pipeline checks](../editor.md#pipeline-checks) |
| 64 | Adapt | Create pipelines after device, format, policy and artifact checks. Issue owner, world, device and policy generation handles. Activate only the complete validated candidate. | [Pipeline checks](../editor.md#pipeline-checks) |
| 65 | Keep | Only renderer systems submit. Recheck grants and costs, measure memory, time, draws, amplification, dispatch and results per package and combined. Preserve recovery controls and record non-preemption and driver risks. | [Pipeline checks](../editor.md#pipeline-checks) |
| 67 | Keep | Revoke queued work immediately, retire submitted work under its original owner and drop late results. On loss avoid indefinite waits, retire allocations safely, requalify resources and recreate handles. Test revocation at recording, submission and delivery. | [Pipeline checks](../editor.md#pipeline-checks) |
| 69 | Keep | Draw protected exit, disconnect, consent, voice, moderation, support and recovery surfaces last. Exclude them from creator captures, histories, passes and results. Preserve priority input and separate editor preview, interaction and rendering grants. | [Game UI and shader assets](../editor.md#game-ui-and-shader-assets) · [Pipeline checks](../editor.md#pipeline-checks) |

### S71 · S1 toolchain inputs

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 73 | History | Separate old engine and trial header sets explain the need to own exact build inputs. Their difference alone gives no device verdict. | [Selection order](../libraries.md#selection-order) |
| 77 | Retire | Slang v2026.24.2 b657bfa7 is an old comparison pin. Record WESL tool, features, modules, profiles and output identities instead. | [Pipeline checks](../editor.md#pipeline-checks) |
| 78 | Retire | Drop mandatory SPIRV-Tools 262bdab4 and b824a462 headers. Record the exact matched validator and grammar for each selected backend and keep validation inputs isolated and bounded. | [Pipeline checks](../editor.md#pipeline-checks) |
| 79 | Adapt | N0 b29b57a0, Vulkan b32b336a, SPIR-V ce4f29cd and Reflect add6af02 are historical. Compare actual layouts, reflected final resources and qualified device support behind private Rust interfaces. | [Pipeline checks](../editor.md#pipeline-checks) |
| 81 | Keep | Include boundary features, rejected capabilities, specialized and optimized variants and wrong-validator caches for every family. Missing independent validation blocks promotion until the matched tool set qualifies. | [Pipeline checks](../editor.md#pipeline-checks) |

## S83 · 4 · Wasm operations, readback and caching

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 85 | Keep | Standardize operations across eleven adapters with scoped handles and typed errors. No direct descriptors, pointers, raw live compilation or unrestricted frames. | [Shader assets](../editor.md#shader-assets) |
| 89 | Keep | Resolve exact provider, ID, parameter layout, valid policy and device generation. Reject stale and foreign references. | [Pipeline checks](../editor.md#pipeline-checks) |
| 90 | Keep | Check material types, finite ranges, array sizes, ownership and schema. Apply accepted updates at a known frame boundary. | [Pipeline checks](../editor.md#pipeline-checks) |
| 91 | Keep | Apply slot policy and notices before replacing an effect. Expire old draw state and leave UI event ownership independent. | [Game UI and shader assets](../editor.md#game-ui-and-shader-assets) · [Pipeline checks](../editor.md#pipeline-checks) |
| 92 | Keep | Bind only approved views and constants. Check dispatch products, pass totals, indirect work and combined limits before recording. | [Pipeline checks](../editor.md#pipeline-checks) |
| 93 | Keep | Limit readback to an approved typed subset of owned outputs with bounded length, outstanding count, byte and rate limits. | [Pipeline checks](../editor.md#pipeline-checks) |
| 94 | Keep | Complete or cancel once through a broker. Return typed copies with request and generation IDs, never stale completions. | [Pipeline checks](../editor.md#pipeline-checks) |
| 96 | Keep | Require disclosure permission across all contributing resources and history. Exclude hidden, foreign, protected, ambiguous and uninitialized inputs. Recheck scope and aggregate limits on nonblocking completion. Client results cannot decide authoritative gameplay. | [Pipeline checks](../editor.md#pipeline-checks) |
| 98 | Keep | Set mandatory source, compiled, concurrent, permutation, path, texture, memory, dispatch, frame and result limits per device class. Intersect all ceilings, reject overflow or missing limits and compare declared, reflected and measured use. | [Pipeline checks](../editor.md#pipeline-checks) |
| 100 | Keep | Block failing joins or packages. Keep eligible save pairs without losing acknowledged progress. Revoke failing effects, isolate repeated loss by device and use protected recovery UI with redacted identity, reason and limit. | [Activation and recovery](../packages.md#activation-and-recovery) · [Pipeline checks](../editor.md#pipeline-checks) |

### S102 · Installed cache

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 104 | Adapt | Namespace derived shader bytes and scratch by owning package in disposable storage. Never mutate releases or include derived state in publication, save, hash or backup. | [Profiles and storage](../packages.md#profiles-and-storage) · [Pipeline checks](../editor.md#pipeline-checks) |
| 105 | Keep | Separate program keys covering closure, variant, layout, tool set, policy, transformations and features from device pipeline keys including final digest, layouts, hardware and driver. No incompatible or cross-package reuse. | [Pipeline checks](../editor.md#pipeline-checks) |
| 106 | Keep | Allow host-only bounded atomic publication per key and generation. Recheck provenance, identity, size, rights and final validation. On doubt rebuild from verified source and reject supplied driver data. | [Pipeline checks](../editor.md#pipeline-checks) |
| 107 | Keep | Scope profile clears to their references. Invalidate package and global generations, drain readers and fences, prevent stale publication and reject changed driver entries. | [Pipeline checks](../editor.md#pipeline-checks) |

## S109 · 5 · Conversion order and acceptance

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 111 | Adapt | Keep isolated baselines temporary. Windows hardware goes first. Linux CPU or cache results cannot qualify graphics. Native Linux and follow-up device checks remain required at their own release gates. | [Products and systems](../README.md#products-and-systems) · [Graphics](../acceptance.md#graphics) |

### S113 · EGP-Wasm signed pack comparison

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 115 | History | The Windows Pack7 C fixture grew from 435 to 2,429 bytes in a six-file 6,354-byte mesh release. Retain pre-start signature, closure and asset checks. Use WESL alongside the guest and glTF or GLB first. | [First import](../editor.md#first-import) |
| 117 | History | The old 30 controls, cached reflection, 18 files totaling 44,639,563 bytes, 300 headless and 100 GPU ticks, seven owners, 43 bodies, seven contacts and four 1440 × 900 views are historical comparisons only. | [Graphics](../acceptance.md#graphics) |
| 119 | Adapt | Repeat with eleven languages, Bevy, process restarts, per-package caches, shared runtimes and all families. Separate mesh from collider, trusted example from distribution and small captures from native 1440p evidence. | [Graphics](../acceptance.md#graphics) · [First import](../editor.md#first-import) |

### S121 · Renderer conversion gates

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 125 | Adapt | S0 inventories actual Bevy producers, device and driver baselines, materials, templates, variants, generated modules, editor entry points and captures. Flag any unobserved route. | [Graphics](../acceptance.md#graphics) |
| 126 | Adapt | S1 qualifies the isolated WESL pipeline, target and independent checks for graphics, compute and all families. Reject excess expansion, missing or malformed inputs, wrong features and lost workers. | [Pipeline checks](../editor.md#pipeline-checks) |
| 127 | Adapt | S2 compares native geometry, lighting, depth, motion, HDR, skinning, transparency, shadows, culling, UI, environment, particles, indirect work, synchronization and compute output at equal resolution. | [Visual quality](../editor.md#visual-quality) |
| 128 | Adapt | S3 verifies lightmaps, compression, previews, gizmos, text diagnostics, defaults, HUD and panels in clean and incremental cooks. Reject legacy formats, graph submissions and publisher binaries. | [Creator workflows](../editor.md#creator-workflows) · [Pipeline checks](../editor.md#pipeline-checks) |
| 129 | Adapt | S4 verifies six families across one asset-only pack and eleven guest language profiles, 72 base combinations per graphical target. Run pre-start checks, authorized replacement, dispatch and bounded results. Observe the effect in the asset-only case with zero guest instances. Require resource and UI isolation under server policy. | [Pipeline checks](../editor.md#pipeline-checks) |
| 130 | Keep | S5 requires comparable cold and warm scenes, all supported variants and devices, predeclared tolerances, cache clear, corruption and concurrent access, policy change, device recreation and failure recovery. | [Graphics](../acceptance.md#graphics) · [Pipeline checks](../editor.md#pipeline-checks) |
| 131 | Adapt | S6 inspects actual build, startup, installs, upgrades, link and loading evidence for prohibited paths and repeats final fidelity and cost checks. Do not remove unrelated sources or tools from vendored Bevy. | [Graphics](../acceptance.md#graphics) |
| 133 | Keep | Record pass, stage, variant, specializations, producer, profile, source and digests, closure, layout, reference, device, driver, timing and outcome. Require exact integer and ABI values, advance tolerances for images and floats, temporal, resize, pause, loss and cold-cache evidence. | [Pipeline checks](../editor.md#pipeline-checks) |
| 135 | Keep | Reject malformed packages, unknown stages, missing or cyclic imports, unsupported features, bad layouts, unbounded or conflicting work, wrong grants or owners, disclosure violations, stale callbacks or pipeline IDs and combined overruns. Test in-flight clear with short traces. | [Graphics](../acceptance.md#graphics) · [Pipeline checks](../editor.md#pipeline-checks) |

## S137 · 6 · Source inventory

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 139 | History | Distinguish engine b4965cd9 and root 476bac5d observations from N0 b29b57a0 and f5e32ebb. No Godot gitlink is needed here. | [Source record](../audit.md#source-record) |

### S141 · Tracked shader files

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 143 | History | The 126 GLSL paths split into 103 renderer or tool inputs, six fixtures and 17 upscalers. Keep the extra root fixture and 116 markers separate. Repeat source, generated and vendor inventory against actual Bevy routes before counting permutations. | [Graphics](../acceptance.md#graphics) |
| 145 | History | Read paths relative to the named folder. Separate 50 ordinary effects from the sibling upscaler. | [Source record](../audit.md#source-record) |
| 147 | History | Five Betsy sources describe texture cooking. | [Source record](../audit.md#source-record) |
| 149 | Adapt | Preserve format and quality tests through the Bevy asset pipeline. | [First import](../editor.md#first-import) |
| 151 | Adapt | Check alpha stitching, BC1, BC4, BC6H and RGB-to-RGBA conversion on approved formats. Compare alpha, channels and HDR fidelity. | [First import](../editor.md#first-import) |
| 153 | History | Five lightmapper_rd sources cover baked lighting. | [Source record](../audit.md#source-record) |
| 155 | Adapt | Evaluate baking and stable import of lightmaps before adding a separate tool. | [Visual quality](../editor.md#visual-quality) |
| 157 | Adapt | Compare area lighting, seam blending, common layout, compute and raster baking with matching UV, exposure and edge references. | [Visual quality](../editor.md#visual-quality) |
| 159 | History | The 27 base renderer_rd shader files combine shared helpers and actual passes. | [Source record](../audit.md#source-record) |
| 161 | Adapt | Map their visible and layout requirements to Bevy render systems with per-route evidence. | [Visual quality](../editor.md#visual-quality) |
| 163 | Adapt | Compare area lights, bicubic filtering, blits, canvas, UI occlusion and signed-distance masking with reference images and clipping. | [Visual quality](../editor.md#visual-quality) |
| 164 | Adapt | Verify UI uniforms, cluster data, debug, rendering, storage and decal schemas under renderer-owned bindings. | [Pipeline checks](../editor.md#pipeline-checks) |
| 165 | Adapt | Compare probe writes, half precision, light data, octahedral encoding and particle simulation and copy across relevant devices. | [Visual quality](../editor.md#visual-quality) |
| 166 | Adapt | Validate sampler and scene schemas, full-size anti-aliasing, illumination, lights and streaming changes across an active camera cut. | [Pipeline checks](../editor.md#pipeline-checks) |
| 167 | Adapt | Compare vertex lighting, skinned transforms and texture blits, including joint changes between frames. | [Visual quality](../editor.md#visual-quality) |
| 169 | History | The 51 effects inputs include one excluded scaler. | [Source record](../audit.md#source-record) |
| 171 | Adapt | Preserve the 50 ordinary effects as reference tests where Bevy implements the capability. Document each replacement or visible gap. | [Visual quality](../editor.md#visual-quality) |
| 173 | Adapt | Check raster blur, shared kernels, bokeh and depth-of-field variants and copies for focus and image edges. | [Visual quality](../editor.md#visual-quality) |
| 174 | Adapt | Verify framebuffer copies, cube projection to dual paraboloid or octahedral maps, and compute and raster luminance reductions. | [Visual quality](../editor.md#visual-quality) |
| 175 | Adapt | Check motion definitions, generation, storage and environment downsampling and filtering across movement and disocclusion. | [Visual quality](../editor.md#visual-quality) |
| 176 | Adapt | Compare octahedral raster filtering, map roughness kernels and compute or raster resolve for seams and stable reflections. | [Visual quality](../editor.md#visual-quality) |
| 177 | Adapt | Test roughness limiting, contact shadows, reflection generation, downsampling, filtering and hierarchical depth around thin objects. | [Visual quality](../editor.md#visual-quality) |
| 178 | Adapt | Compare reflections, shadow frustum boundaries, SMAA edges, weights and blending, plus deterministic sorting. | [Visual quality](../editor.md#visual-quality) |
| 179 | Adapt | Inspect specular composition, screen-space downsampling, occlusion, blur, importance and interleave stability. | [Visual quality](../editor.md#visual-quality) |
| 180 | Adapt | Compare screen-space indirect lighting, blur, importance and interleave with subsurface and native-size temporal resolve in motion. | [Visual quality](../editor.md#visual-quality) |
| 181 | Trial | Verify tone mapping. Qualify optional shading rates only where they preserve native dimensions and the required image target. | [Visual quality](../editor.md#visual-quality) |
| 183 | Retire | No upscaler in supported gameplay or editor preview. | [Visual quality](../editor.md#visual-quality) |
| 185 | Retire | Exclude fsr_upscale from the native presentation path. | [Visual quality](../editor.md#visual-quality) |
| 187 | History | The old FSR2 renderer folder contained eight integration inputs. | [Source record](../audit.md#source-record) |
| 189 | Retire | Drop all eight FSR2 renderer stages under the native-size rule. | [Visual quality](../editor.md#visual-quality) |
| 191 | Retire | Do not import FSR2 accumulation, reactive mask, luminance pyramid, depth clipping, lock or sharpening passes. | [Visual quality](../editor.md#visual-quality) |
| 192 | Retire | Leave FSR2 previous depth reconstruction and transparency or composition mask generation out. | [Visual quality](../editor.md#visual-quality) |
| 194 | History | Twelve environment sources describe indirect light, sky and volume behavior. | [Source record](../audit.md#source-record) |
| 196 | Adapt | Compare environment features through Bevy's lighting and environment systems before selecting extensions. | [Visual quality](../editor.md#visual-quality) |
| 198 | Adapt | Test indirect light, probe visualization, direct contribution, integration and preprocessing. The old SDFGI implementation is replaceable. | [Visual quality](../editor.md#visual-quality) |
| 199 | Adapt | Check sky, fog generation and composition and voxel lighting, debug and distance-field equivalents with a changing environment. | [Visual quality](../editor.md#visual-quality) |
| 201 | History | Four files belonged to the old clustered forward renderer. | [Source record](../audit.md#source-record) |
| 203 | Adapt | Use Bevy PBR and light clustering and qualify scene quality on target hardware. | [Visual quality](../editor.md#visual-quality) |
| 205 | Adapt | Compare normal precision, integrated reflectance and clustered geometry or lighting layouts. No inherited Forward+ implementation requirement. | [Visual quality](../editor.md#visual-quality) |
| 207 | History | The first three fixtures exercised the Python GLSL builder. | [Source record](../audit.md#source-record) |
| 209 | Adapt | Replace its build assertions with source and closure tests for creator WESL. | [Pipeline checks](../editor.md#pipeline-checks) |
| 211 | Adapt | Test a common import, a bounded compute entry and a paired vertex and fragment program before packaging. | [Pipeline checks](../editor.md#pipeline-checks) |
| 213 | History | Three more fixtures exercised Godot's device-specific builder. | [Source record](../audit.md#source-record) |
| 215 | Adapt | Cover final Bevy pipeline assembly independently of frontend tests. | [Pipeline checks](../editor.md#pipeline-checks) |
| 217 | Adapt | Recheck include identity, compute workgroup and graphics stage interface on final specialization and cache reuse. | [Pipeline checks](../editor.md#pipeline-checks) |
| 219 | History | The vendor FSR2 directory adds eight separate files to the path count. | [Source record](../audit.md#source-record) |
| 221 | Retire | Exclude the vendor upscaler as well as its renderer wrapper. | [Visual quality](../editor.md#visual-quality) |
| 223 | Retire | No vendor accumulation, reactive, luminance, clip, lock or RCAS implementation enters the supported path. | [Visual quality](../editor.md#visual-quality) |
| 224 | Retire | Exclude the vendor depth-reconstruction and TCR generation pair too. | [Visual quality](../editor.md#visual-quality) |

### S226 · Embedded and generated sources

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 228 | History | A broad historical scan counted 116 markers in 38 files and a narrow scan 46 in 26. Inspect actual generated and active pipelines because comments, tests and names may match. | [Graphics](../acceptance.md#graphics) |
| 232 | Adapt | Compare animation timeline preview, poses and stepping inside the Bevy viewport. | [First viewport](../editor.md#first-viewport) |
| 233 | Adapt | Verify chain IK visualization follows current joint positions and survives undo. | [Creator workflows](../editor.md#creator-workflows) |
| 234 | Adapt | Cover spring-bone guides and changing joint limits during preview. | [Creator workflows](../editor.md#creator-workflows) |
| 235 | Adapt | Test two-bone IK targets, bends and picking with scaled parents. | [Creator workflows](../editor.md#creator-workflows) |
| 236 | Adapt | Replace 3D editor overlays with Bevy gizmos, selection and depth checks across viewport scaling. | [First viewport](../editor.md#first-viewport) |
| 237 | Adapt | Verify skeleton guides and selected joint overlays against the animated pose. | [Creator workflows](../editor.md#creator-workflows) |
| 238 | Adapt | Preview volume textures with correct slice selection and bounds. | [First import](../editor.md#first-import) |
| 239 | Adapt | Preview ordinary textures including color space, alpha and mip selection. | [First import](../editor.md#first-import) |
| 240 | Adapt | Verify layered and array image selection without exposing unrelated slices. | [First import](../editor.md#first-import) |
| 241 | Adapt | Replace old shader text diagnostics with WESL source locations and typed feedback. | [Creator workflows](../editor.md#creator-workflows) |
| 242 | Adapt | Route editor shader tooling through the same pinned WESL checks used by export. | [Creator workflows](../editor.md#creator-workflows) |
| 243 | Adapt | Inspect actual generated compression passes and verify supported output blocks in a clean cook. | [First import](../editor.md#first-import) |
| 244 | Defer | Exclude OpenXR visibility masks until XR becomes an approved target. | [Visual quality](../editor.md#visual-quality) |
| 245 | Defer | Defer XR composition layers and require target-specific checks before enabling. | [Visual quality](../editor.md#visual-quality) |
| 246 | Retire | No Godot visual shader editor plugin. Offer source tools and parameter inspectors. | [Creator workflows](../editor.md#creator-workflows) |
| 247 | Retire | Do not publish or load legacy shader graph assets. | [Shader assets](../editor.md#shader-assets) |
| 248 | Retire | Leave the old visual shader generation implementation out. Maintain typed source declarations. | [Shader assets](../editor.md#shader-assets) |
| 249 | Retire | Do not expose compatibility graph headers or node interfaces through the SDK. | [Shader assets](../editor.md#shader-assets) |
| 250 | Retire | Replace particle graph generation with declared emitter behavior through the bounded particle family. | [Shader assets](../editor.md#shader-assets) |
| 251 | Adapt | Check 3D trails for stable geometry, color and transparency over time in Bevy. | [Visual quality](../editor.md#visual-quality) |
| 252 | Adapt | Compare picker gradients, shape masks and selection feedback in the owning native UI. | [Game UI and shader assets](../editor.md#game-ui-and-shader-assets) |
| 253 | Adapt | Preserve useful non-shader graph interactions such as pan, zoom and connections independently of shader authoring. | [Creator workflows](../editor.md#creator-workflows) |
| 254 | Adapt | Qualify fog material defaults and typed parameters on an authored volume. | [Visual quality](../editor.md#visual-quality) |
| 255 | Adapt | Test sky material variants, cubemap and environment response under changed lighting. | [Visual quality](../editor.md#visual-quality) |
| 256 | Adapt | Verify blit material sampling, orientation and color. | [Visual quality](../editor.md#visual-quality) |
| 257 | Adapt | Compare canvas blending, texture handling and clipping in game UI. | [Game UI and shader assets](../editor.md#game-ui-and-shader-assets) |
| 258 | Adapt | Verify stock material generation and defaults against the declared Bevy material schema. | [Pipeline checks](../editor.md#pipeline-checks) |
| 259 | Adapt | Qualify particle material specialization within the emitter's resource limits. | [Pipeline checks](../editor.md#pipeline-checks) |
| 260 | Adapt | Trace actual fog pipeline construction and validate transitions and history. | [Visual quality](../editor.md#visual-quality) |
| 261 | Adapt | Inventory sky producers and compare environment updates against displayed output. | [Visual quality](../editor.md#visual-quality) |
| 262 | Adapt | Check clustered scene specialization, generated layouts and render requests with different lights. | [Visual quality](../editor.md#visual-quality) |
| 263 | Adapt | Inspect the active 2D and UI draw path for custom material and texture cases. | [Game UI and shader assets](../editor.md#game-ui-and-shader-assets) |
| 264 | Adapt | Compare renderer material binding implementation, defaults and errors on bad layouts. | [Pipeline checks](../editor.md#pipeline-checks) |
| 265 | Adapt | Keep private binding definitions behind typed layouts and verify declaration compatibility. | [Pipeline checks](../editor.md#pipeline-checks) |
| 266 | Adapt | Test particle storage limits, default resources and diagnostics for unavailable buffers. | [Pipeline checks](../editor.md#pipeline-checks) |
| 267 | Adapt | Verify texture defaults, views and missing-resource reporting. | [Pipeline checks](../editor.md#pipeline-checks) |
| 268 | Retire | Retire the Godot shader grammar. WESL is the public source contract. | [Shader assets](../editor.md#shader-assets) |
| 269 | Adapt | Replace legacy parser tests with WESL valid, invalid and diagnostic fixtures. | [Pipeline checks](../editor.md#pipeline-checks) |
| 271 | History | The second scan found 16 additional candidates among 49 setters and bytecode paths. Distinguish actual shader consumers from unrelated setters during inventory. | [Graphics](../acceptance.md#graphics) |
| 273 | Adapt | Check material editor previews against exported layouts and change notifications. | [Creator workflows](../editor.md#creator-workflows) |
| 274 | Retire | Exclude old glslang registration from creator entry points. | [Shader assets](../editor.md#shader-assets) |
| 275 | Retire | No public C++ shader compiler header or direct caller compilation. | [Shader assets](../editor.md#shader-assets) |
| 276 | Adapt | Trace lightmap tool generation and dependency invalidation for offline and incremental cooks. | [First import](../editor.md#first-import) |
| 277 | Adapt | Replace mutable Godot shader resources with stable, versioned asset handles. | [Shader assets](../editor.md#shader-assets) |
| 278 | Adapt | Resolve imported source through declared package modules with no external path search. | [Pipeline checks](../editor.md#pipeline-checks) |
| 279 | Adapt | Load typed source assets and reject incompatible old shader file formats. | [Pipeline checks](../editor.md#pipeline-checks) |
| 280 | Adapt | Headless material checks must validate declared contracts without manufacturing GPU proof. | [Pipeline checks](../editor.md#pipeline-checks) |
| 281 | Retire | Drop dummy storage API declarations in favor of a device-independent asset schema. | [Pipeline checks](../editor.md#pipeline-checks) |
| 282 | Adapt | Trace Bevy pipeline preparation and specialization rather than exposing ShaderRD. | [Pipeline checks](../editor.md#pipeline-checks) |
| 283 | Adapt | Restrict final program use and GPU submission to trusted renderer systems. | [Pipeline checks](../editor.md#pipeline-checks) |
| 284 | Retire | The guest SDK exposes no native rendering device declarations. | [Shader assets](../editor.md#shader-assets) |
| 285 | Retire | Remove device binding equivalents from the public operation set. Allow only approved typed requests. | [Shader assets](../editor.md#shader-assets) |
| 286 | Retire | No old global rendering server interface is needed for creators. | [Shader assets](../editor.md#shader-assets) |
| 287 | Retire | Do not wrap the legacy default rendering server. Compose Bevy render plugins. | [Shader assets](../editor.md#shader-assets) |
| 288 | Adapt | Verify shared material schema compatibility across editor, client and headless checks. | [Pipeline checks](../editor.md#pipeline-checks) |

### S290 · Non-file entry points and deletion checks

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 294 | Adapt | Audit internal and public routes separately for unexpected compilation or bytecode loading. Keep trusted engine inputs isolated from creator submissions. | [Pipeline checks](../editor.md#pipeline-checks) |
| 295 | Retire | Exclude graph converters, compatibility registrations and old include loaders. Preserve independently needed non-shader graph controls in the editor. | [Creator workflows](../editor.md#creator-workflows) |
| 296 | Retire | Exclude FSR allocation, branches, labels and dispatch. Check native anti-aliasing, other effects and motion separately. | [Visual quality](../editor.md#visual-quality) |
| 297 | Adapt | Verify no project, UI or export setting permits reduced main-scene reconstruction. Compare actual scene and output extents again after resize. | [Visual quality](../editor.md#visual-quality) |
| 298 | Adapt | Inspect active dependency, generated output and shipped notice sets. Exclude obsolete FSR-only rules and caches from products while retaining upstream attribution and source integrity. | [Graphics](../acceptance.md#graphics) |
| 299 | Adapt | Replace old shader generators, include tables, importers and baker routes with WESL dependency records and platform-specific trusted builds. Compare clean and incremental outputs. | [Pipeline checks](../editor.md#pipeline-checks) |
| 300 | Adapt | Use packaged WESL for the drone material and native and guest compute fixtures for results, synchronization and denial. Verify blended poses and instancing with no managed host. | [Pipeline checks](../editor.md#pipeline-checks) · [Visual quality](../editor.md#visual-quality) |
| 302 | Keep | Reconcile S0 file inventory with build receipts and live pipelines. Give every discovered retained specialization an individual S5 result. No automatic source deletion from scan data. | [Graphics](../acceptance.md#graphics) |

## Source formatting

Each original heading carries its line number above. The following physical lines complete the count. Table headings supply column names to their associated decisions.

**Table headings (8)**
13, 30, 45, 75, 87, 123, 230, 292.

**Table dividers (8)**
14, 31, 46, 76, 88, 124, 231, 293.

**Empty lines (88)**
2, 4, 6, 8, 10, 12, 19, 21, 23, 25, 27, 29, 38, 40, 42, 44, 53, 55, 57, 66, 68, 70,
72, 74, 80, 82, 84, 86, 95, 97, 99, 101, 103, 108, 110, 112, 114, 116, 118, 120, 122, 132, 134, 136,
138, 140, 142, 144, 146, 148, 150, 152, 154, 156, 158, 160, 162, 168, 170, 172, 182, 184, 186, 188, 190, 193,
195, 197, 200, 202, 204, 206, 208, 210, 212, 214, 216, 218, 220, 222, 225, 227, 229, 270, 272, 289, 291, 301.
