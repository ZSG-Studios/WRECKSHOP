# Fixture and validation decisions

[Plan](../README.md) · [Check order](../delivery.md) · [Acceptance register](../acceptance.md)

Use this index to find the intended WRECKSHOP check for each item grouped in the archived embedded audit. E numbers are that audit's group labels. The paths and IDs name historical inputs. A replacement describes a planned test. Its implementation, owner, matched execution result and recovery point remain necessary before closing a gate. CORE-00 is a WRECKSHOP check separate from the EGP check IDs. C08 names a [creator exercise](../acceptance.md#creator-exercises). No EGP project file, test driver or registry is a WRECKSHOP build dependency.

The source lists **48 scenes and resources**, **35 supporting files** and **45 validation IDs**. New tests may share setup. They must retain separately observable outcomes for every relevant behavior. Preserve negative expectations and record any approved difference when transferring an actual test.

**Tooling changes.** Preserve the [frozen rows](../../../tools/tests/register.json)
for traceability. The [workspace contract](../../skills/tooling.md#portable-pipeline)
supersedes the old driver names in E547 and E550. Through `xmake ws`,
verify argument forwarding, expected errors, child exit propagation and
the pinned launcher on Windows first. Repeat on each qualified backend.
Keep the N1 and R5 verdicts separate. Preserve historical results at the
scope actually exercised.

## Scene and resource cases

| Source | Historical path | Check | WRECKSHOP disposition |
| --- | --- | --- | --- |
| E474 | `egp-project/demos/egp_demo/egp_demo.tscn` | [N3](../acceptance.md#native-and-guest-foundation) · [S4](../acceptance.md#graphics) | Recreate the interaction and instanced drone blend as a public package with WESL. No host gameplay script. |
| E475 | `egp-validation/addon-scene-export-check/main.tscn` | [R5](../acceptance.md#native-and-guest-foundation) | Cook the test scene by explicit manifest and verify referenced assets even with no companion C# project. |
| E475 | `egp-validation/exported-addon-check/check.tscn` | [R5](../acceptance.md#native-and-guest-foundation) · [N4](../acceptance.md#native-and-guest-foundation) | Launch the installed package from a clean machine without external project registration. |
| E475 | `egp-validation/tests/quality_addons/runner/QualityAddons.tscn` | [R6](../acceptance.md#native-and-guest-foundation) | Repeat installation over old files and reject obsolete descriptors and native addon payloads. |
| E476 | `egp-validation/csharp-glue/main.tscn` | [N2](../acceptance.md#native-and-guest-foundation) | Compile an external managed guest against generated SDK calls without loading a host CLR. |
| E476 | `egp-validation/project-overlay/demos/gde_bindings/gde_bindings_check.tscn` | [N2](../acceptance.md#native-and-guest-foundation) | Retire GDE-specific binding shape. Retain the equivalent operation, error and handle checks at ABI v2. |
| E476 | `egp-validation/project-overlay/tests/test_generated_bindings.tscn` | [0B-REF](../acceptance.md#native-and-guest-foundation) | Regenerate disposable bindings in two clean roots from the tracked definitions and pinned generator. Compare outputs and independently authored wire expectations. A mismatched schema fails in each supported adapter. See the [SDK evidence layers](../sdk-tests.md#evidence-by-layer). |
| E477 | `egp-validation/jolt-default-physics/main.tscn` | [R3](../acceptance.md#native-and-guest-foundation) | Count one Rapier step per active authoritative space and reject a duplicate owner. |
| E477 | `egp-validation/jolt-determinism/main.tscn` | [N3](../acceptance.md#native-and-guest-foundation) | Compare identical tick inputs, ordered contact events and restored state against an uninterrupted control. |
| E477 | `egp-validation/physics-2d/main.tscn` | [N3](../acceptance.md#native-and-guest-foundation) | Exercise Rapier 2D rotation, contacts, query ordering, restore and sleep behavior independently of 3D. |
| E477 | `egp-validation/project-overlay/tests/physics_api_boundaries/test_physics_api_boundaries.tscn` | [N2](../acceptance.md#native-and-guest-foundation) | Verify typed query and mutation limits with a positive operation and a denied target. |
| E477 | `egp-validation/project-overlay/tests/test_ecs_physics.tscn` | [R3](../acceptance.md#native-and-guest-foundation) | Confirm a single ECS body binding, transform, contact sequence and balanced removal. |
| E478 | `egp-validation/new-project-check/main.tscn` | [CORE-00](../acceptance.md#wreckshop-checks) · [N1](../acceptance.md#native-and-guest-foundation) | Start and exit the [blank experience](../core.md#the-blank-experience) with no Sandbox under CORE-00. Under N1 create a clean blank project without Sandbox, editor tools or host .NET. |
| E478 | `egp-validation/project-overlay/tests/harness/harness_smoke.tscn` | [N1](../acceptance.md#native-and-guest-foundation) · [N0-REG](../acceptance.md#native-and-guest-foundation) | Select and execute one named fixture, then intentionally fail it and verify a nonzero exit. |
| E478 | `egp-validation/project-overlay/tests/harness/release_test_entry.tscn` | [N4](../acceptance.md#native-and-guest-foundation) | Start the installed release entry without authoring services, test hooks or stale project settings. |
| E478 | `egp-validation/project-overlay/tests/index/test_level_index.tscn` | [N0-REG](../acceptance.md#native-and-guest-foundation) | Discover every expected ID exactly once. Report missing, unexpected and skipped tests separately. |
| E478 | `egp-validation/quit-crash-check/main.tscn` | [N1](../acceptance.md#native-and-guest-foundation) · [N4](../acceptance.md#native-and-guest-foundation) | Fail partway through startup. Stop all started services once and verify clean exit. |
| E479 | `egp-validation/project-overlay/demos/friflo_ecs/test_multi_mesh.tscn` | [S2](../acceptance.md#graphics) | Check instanced transforms, colors and visibility against a matching scene after batched extraction. |
| E479 | `egp-validation/project-overlay/tests/friflo_ecs/test_friflo_ecs_host.tscn` | [0A](../acceptance.md#native-and-guest-foundation) | Replace the Friflo host with Bevy entities. Check hierarchy, stable identity and stale handle failure. |
| E479 | `egp-validation/project-overlay/tests/scene-integration/friflo_main_scene.tscn` | [R3](../acceptance.md#native-and-guest-foundation) | Load a hierarchy through the authored scene model. Confirm only one simulation owns each object. |
| E480 | `egp-validation/project-overlay/tests/addon_contracts/limbo_plan.tres` | [R3](../acceptance.md#native-and-guest-foundation) · [CREATOR-02](../acceptance.md#gameplay-editor-and-services) · [C08](../acceptance.md#creator-exercises) | Reauthor the behavior resource as typed data and round-trip it under R3. Refuse unresolved task and state references before C08 runs it. |
| E480 | `egp-validation/project-overlay/tests/addon_contracts/test_limbo_contracts.tscn` | [CREATOR-02](../acceptance.md#gameplay-editor-and-services) · [C08](../acceptance.md#creator-exercises) | Exercise C08 through the declared task contract, including missing access and cancellation. |
| E480 | `egp-validation/project-overlay/tests/gameplay_libraries/test_limboai_debugger.tscn` | [TOOL-01](../acceptance.md#gameplay-editor-and-services) | Inspect an active behavior tree and its transitions through a read-only [diagnostics view](../diagnostics.md#acceptance). Closing the view cannot advance simulation. |
| E480 | `egp-validation/project-overlay/tests/gameplay_libraries/test_limboai_level.tscn` | [CREATOR-02](../acceptance.md#gameplay-editor-and-services) · [C08](../acceptance.md#creator-exercises) | Exercise sensing, path changes and cancellation while the target moves and disappears. |
| E480 | `egp-validation/project-overlay/tests/test_limboai.tscn` | [CREATOR-02](../acceptance.md#gameplay-editor-and-services) · [C08](../acceptance.md#creator-exercises) | Check ordered transitions and exactly one interruption or completion with no LimboAI dependency. |
| E481 | `egp-validation/project-overlay/tests/addon_contracts/test_opus_contracts.tscn` | [R2](../acceptance.md#native-and-guest-foundation) | Test stateful voice encoder and decoder setup, packet progression and reset. |
| E481 | `egp-validation/project-overlay/tests/addon_contracts/test_opus_errors.tscn` | [R2](../acceptance.md#native-and-guest-foundation) | Exercise malformed and missing frames and verify controlled recovery. |
| E481 | `egp-validation/project-overlay/tests/gameplay_libraries/test_opus_level.tscn` | [OPS-01](../acceptance.md#distribution-and-operations) | Verify voice routing, mute and cancellation through a live session with changing recipients. |
| E481 | `egp-validation/project-overlay/tests/test_opus.tscn` | [R2](../acceptance.md#native-and-guest-foundation) | Compare codec round trips, repeated reset and clean teardown without an external extension. |
| E482 | `egp-validation/project-overlay/tests/gameplay_libraries/test_fastnoise2_level.tscn` | [R2](../acceptance.md#native-and-guest-foundation) | Compare FastNoise2 and FastSIMD batch samples, procedural textures, tile seams and CPU paths. Refuse a mismatched version or seed algorithm. |
| E483 | `egp-validation/project-overlay/tests/gameplay_libraries/test_glaze_level.tscn` | [R2](../acceptance.md#native-and-guest-foundation) | Load typed scene, profile and manifest fixtures via Glaze. Report specific input errors before migrating any current reader. |
| E483 | `egp-validation/project-overlay/tests/glaze/benchmark_glaze.tscn` | [R2](../acceptance.md#native-and-guest-foundation) | Benchmark Glaze on the same valid and invalid records cold and warm, including allocations and equivalent output. |
| E483 | `egp-validation/project-overlay/tests/glaze/test_glaze_codec.tscn` | [R2](../acceptance.md#native-and-guest-foundation) | Test Glaze JSON and BEVE round trips, sequence precision, string IDs, escaped text, duplicates, limits and error positions. |
| E483 | `egp-validation/project-overlay/tests/glaze/test_glaze_query.tscn` | [R2](../acceptance.md#native-and-guest-foundation) | Compare typed Glaze query hits, misses, selected fields, wrong types and absent optional fields. |
| E483 | `egp-validation/project-overlay/tests/glaze/test_glaze_variant_wire.tscn` | [R2](../acceptance.md#native-and-guest-foundation) | Retire generic public Variant serialization. Verify private Glaze schema conversion and no generic guest binding. |
| E484 | `egp-validation/project-overlay/tests/network-impairment/network_impairment.tscn` | [R4](../acceptance.md#native-and-guest-foundation) | Exercise real connections under delay, loss and jitter. Check corrections and resync. |
| E484 | `egp-validation/project-overlay/tests/networking/network_contracts.tscn` | [R4](../acceptance.md#native-and-guest-foundation) | Verify protocol versions, audience-specific component schemas and acknowledged baselines. |
| E484 | `egp-validation/project-overlay/tests/networking/network_scenarios.tscn` | [R4](../acceptance.md#native-and-guest-foundation) | Run join, leave, rejoin and late deletion cases with two independently observed clients. |
| E484 | `egp-validation/project-overlay/tests/socket_free_network_contracts/test_socket_free_network_contracts.tscn` | [R4](../acceptance.md#native-and-guest-foundation) | Run encoding, decoding and ordering tests without sockets, preserving a separate real-link requirement. |
| E484 | `egp-validation/project-overlay/tests/test_ecs_litenet.tscn` | [R4](../acceptance.md#native-and-guest-foundation) | Replicate changed ECS state, filter private fields and reconcile destruction and ID reuse. |
| E484 | `egp-validation/project-overlay/tests/test_litenet.tscn` | [R4](../acceptance.md#native-and-guest-foundation) | Use actual Lightyear loopback and record connection establishment, message delivery and teardown. |
| E485 | `egp-validation/project-overlay/tests/test_joltln.tscn` | [R4](../acceptance.md#native-and-guest-foundation) | Replace managed drivers with fixed tick history. Correct and replay Rapier 2D without live double stepping. |
| E485 | `egp-validation/project-overlay/tests/test_joltln_3d.tscn` | [R4](../acceptance.md#native-and-guest-foundation) | Repeat correction on a moving support in Rapier 3D. Keep attached poses and contact state consistent. |
| E485 | `egp-validation/project-overlay/tests/test_rollback.tscn` | [N3](../acceptance.md#native-and-guest-foundation) · [R4](../acceptance.md#native-and-guest-foundation) | Restore a checkpoint, replay pending inputs and check authoritative hashes, resync and exactly-once effects. |
| E486 | `egp-validation/tests/quality_core/scroll/main.tscn` | [UI-01](../acceptance.md#gameplay-editor-and-services) | Test scroll limits, selection, focus, keyboard and resize on Windows and later Linux X11 and Wayland where supported. |
| E487 | `egp-validation/vulkan-core/main.tscn` | [S1](../acceptance.md#graphics) · [S4](../acceptance.md#graphics) | Run native and guest compute separately, compare cold and warm results and reject arbitrary binary input. |
| E487 | `egp-validation/vulkan-resize-recreation/main.tscn` | [S5](../acceptance.md#graphics) | Trace surface recreation across repeated size and scale changes. Retire previous resources and verify displayed dimensions. |
| E487 | `egp-validation/vulkan-window-lifecycle/main.tscn` | [S5](../acceptance.md#graphics) · [S6](../acceptance.md#graphics) | Open, minimize, restore and close a real window. Verify presentation and clean device teardown on the final package. |

## Project and export inputs

| Source | Historical path | Check | WRECKSHOP disposition |
| --- | --- | --- | --- |
| E497 | `egp-project/addons/gde_litenet/GodotLiteNet.References.props` | [R4](../acceptance.md#native-and-guest-foundation) | Retire the copied LiteNet props. Verify the selected transport through the actual dependency graph. |
| E498 | `egp-project/egp-project.csproj` | [N2](../acceptance.md#native-and-guest-foundation) | Build the example as public guest and data packages without a managed host project. |
| E498 | `egp-project/egp-project.sln` | [N1](../acceptance.md#native-and-guest-foundation) | Use Cargo workspace membership and Xmake tasks. Retire the engine-side managed solution. |
| E498 | `egp-project/project.godot` | [R3](../acceptance.md#native-and-guest-foundation) | Launch an explicitly selected experience with a versioned document and no neighbor discovery. |
| E499 | `egp-validation/addon-scene-export-check/export_presets.cfg` | [R5](../acceptance.md#native-and-guest-foundation) | Replace broad preset inclusion with a target-specific inventory and compare staged assets. |
| E499 | `egp-validation/addon-scene-export-check/project.godot` | [R5](../acceptance.md#native-and-guest-foundation) | Ensure standalone scene export works with no adjacent C# project. |
| E500 | `egp-validation/csharp-glue/GlueCheck.csproj` | [N2](../acceptance.md#native-and-guest-foundation) | Isolate managed guest compiler setup and verify current bindings against the selected SDK. |
| E500 | `egp-validation/csharp-glue/project.godot` | [N2](../acceptance.md#native-and-guest-foundation) | Test the generated guest from an explicit fixture manifest without a legacy project loader. |
| E501 | `egp-validation/exported-addon-check/addon-export-check.csproj` | [R5](../acceptance.md#native-and-guest-foundation) | Check exported package contents from a clean external consumer with no native addon assembly. |
| E501 | `egp-validation/exported-addon-check/addon-export-check.sln` | [N4](../acceptance.md#native-and-guest-foundation) | Verify the installed product needs no author solution or working directory. |
| E501 | `egp-validation/exported-addon-check/export_presets.cfg` | [R5](../acceptance.md#native-and-guest-foundation) | Select a matched prebuilt template for each OS and reject unexpected files. |
| E501 | `egp-validation/exported-addon-check/project.godot` | [N4](../acceptance.md#native-and-guest-foundation) | Open an installed public package from its manifest, independently of project scanning. |
| E502 | `egp-validation/jolt-default-physics/JoltDefaultPhysics.csproj` | [N1](../acceptance.md#native-and-guest-foundation) | Build native Rapier support independently of managed Jolt drivers. |
| E502 | `egp-validation/jolt-default-physics/project.godot` | [R3](../acceptance.md#native-and-guest-foundation) | Select the headless fixed-step fixture by ID with explicit physics features. |
| E503 | `egp-validation/jolt-determinism/JoltDeterminism.csproj` | [N3](../acceptance.md#native-and-guest-foundation) | Pin the replay test build and deterministic settings rather than the old project compiler. |
| E503 | `egp-validation/jolt-determinism/project.godot` | [N3](../acceptance.md#native-and-guest-foundation) | Launch a matched trace twice and compare restored logical state and contacts. |
| E504 | `egp-validation/new-project-check/FirstProject.csproj` | [TOOL-01](../acceptance.md#gameplay-editor-and-services) | Generate a clean project and check its templates without a host SDK. |
| E504 | `egp-validation/new-project-check/project.godot` | [TOOL-01](../acceptance.md#gameplay-editor-and-services) | Reopen an empty experience and verify no hidden Sandbox requirement. |
| E505 | `egp-validation/physics-2d/Physics2DFixture.csproj` | [R3](../acceptance.md#native-and-guest-foundation) | Build the 2D service test using the actual Rapier 2D profile. |
| E505 | `egp-validation/physics-2d/project.godot` | [R3](../acceptance.md#native-and-guest-foundation) | Run the 2D fixture independently of the 3D demo and check dimensions and restored rotation. |
| E506 | `egp-validation/project-overlay/tests/ValidationOnly.targets` | [N0-REG](../acceptance.md#native-and-guest-foundation) · [REL-01](../acceptance.md#release-and-compatibility) | At N0-REG, inventory the test overlay inputs and mark them validation-only. At REL-01, inspect the final installed packages and verify those files are absent. |
| E507 | `egp-validation/quit-crash-check/QuitCrashCheck.csproj` | [N1](../acceptance.md#native-and-guest-foundation) | Link a native startup failure case with the product's actual service lifecycle. |
| E507 | `egp-validation/quit-crash-check/project.godot` | [N4](../acceptance.md#native-and-guest-foundation) | Start the failed-launch fixture and verify no abandoned worker, handle or retained world. |
| E508 | `egp-validation/signal-recovery/swarm/SignalRecoverySwarm.csproj` | [R4](../acceptance.md#native-and-guest-foundation) | Retain distinct identities, impairment, recipient filtering, rejoin and saturation refusal in the protocol regression. Bot counts do not qualify the yard. |
| E509 | `egp-validation/tests/managed-package-cache/CacheCheck.csproj` | [N2](../acceptance.md#native-and-guest-foundation) · [N4](../acceptance.md#native-and-guest-foundation) | Validate a clean offline C# creator feed, then remove the SDK from the prebuilt-play environment. |
| E510 | `egp-validation/tests/quality_addons/runner/QualityAddons.csproj` | [R5](../acceptance.md#native-and-guest-foundation) | Run the selected service, package and negative checks with the same runner manifest. |
| E510 | `egp-validation/tests/quality_addons/runner/project.godot` | [R5](../acceptance.md#native-and-guest-foundation) | Bind the test data and entry to a named subject, independent of project file scanning. |
| E511 | `egp-validation/tests/quality_core/scroll/ScrollRegression.csproj` | [UI-01](../acceptance.md#gameplay-editor-and-services) | Replace managed scroll code with the actual UI implementation and keyboard tests. |
| E511 | `egp-validation/tests/quality_core/scroll/project.godot` | [UI-01](../acceptance.md#gameplay-editor-and-services) | Launch the scrolling view on real display configurations and verify focus and bounds. |
| E512 | `egp-validation/vulkan-core/VulkanCoreSmoke.csproj` | [S1](../acceptance.md#graphics) | Keep native renderer probes independent of managed SDKs. Verify WESL and result identities. |
| E512 | `egp-validation/vulkan-core/project.godot` | [S4](../acceptance.md#graphics) | Select compute fixture assets by package contract and verify cold and warm runs. |
| E513 | `egp-validation/vulkan-resize-recreation/VulkanResizeRecreation.csproj` | [S5](../acceptance.md#graphics) | Drive resizing through the native surface owner and observe resource retirement. |
| E513 | `egp-validation/vulkan-resize-recreation/project.godot` | [S5](../acceptance.md#graphics) | Reproduce scale and resize transitions from a fixed window fixture. |
| E514 | `egp-validation/vulkan-window-lifecycle/VulkanWindowLifecycle.csproj` | [S6](../acceptance.md#graphics) | Qualify native window lifetime without managed initialization. |
| E514 | `egp-validation/vulkan-window-lifecycle/project.godot` | [S6](../acceptance.md#graphics) | Launch the packaged window case with explicit backend selection and record shutdown. |

## Validation entries

| Source | Historical ID | Check | WRECKSHOP disposition |
| --- | --- | --- | --- |
| E545 | `build-engine-generator` | [N1](../acceptance.md#native-and-guest-foundation) · [R1](../acceptance.md#native-and-guest-foundation) | Compare cold and incremental native service registration and generated binding outputs. |
| E545 | `build-cpp-cache` | [N0-REG](../acceptance.md#native-and-guest-foundation) | Retire GDE-specific cache rules. Test actual Rust and guest build cache invalidation on consumed headers or schemas. |
| E545 | `build-generator-cli-ownership` | [R5](../acceptance.md#native-and-guest-foundation) | Use one generator owner through the workspace CLI. Compare editor and CLI output and reject conflicting writers. |
| E546 | `build-ci-evidence` | [N0](../acceptance.md#native-and-guest-foundation) | Record revision, toolchain, profile, artifact and execution receipts for every expected job run locally. Hosted builds are only an extra check ([D-12](../decisions.md)). |
| E546 | `build-ecosystem-output` | [R0](../acceptance.md#native-and-guest-foundation) | Compare expected products to files in the correct source, build and release locations. |
| E546 | `build-registry-contract` | [N0-REG](../acceptance.md#native-and-guest-foundation) | Verify unique test IDs, complete required inputs and proper failure on missing fixtures. |
| E546 | `tests-internal-cpu-contract` | [N0](../acceptance.md#native-and-guest-foundation) | Run internal CPU tests without a display and retain actual command, output and exit evidence. |
| E546 | `secondary-physical-evidence` | [R5](../acceptance.md#native-and-guest-foundation) | Require execution on each claimed physical target separately from cross-build or simulator evidence. |
| E547 | `build-adapter-python` | [N1](../acceptance.md#native-and-guest-foundation) | Replace the Python-specific adapter with tested argument flow from the workspace launcher to the owning build tool. |
| E547 | `build-windows-resolver` | [N1](../acceptance.md#native-and-guest-foundation) | Resolve the intended portable Windows tools without depending on a globally installed SDK. |
| E547 | `build-adapter-flag-argv` | [N1](../acceptance.md#native-and-guest-foundation) | Verify exact compiler and warning flags and invalidate evidence when warning policy changes. |
| E547 | `build-adapter-link-plan` | [N1](../acceptance.md#native-and-guest-foundation) | Compare the planned links to effective features, libraries and actual runtime dependencies per target. |
| E548 | `libraries-inventory` | [N0-REG](../acceptance.md#native-and-guest-foundation) | Verify full source and patch receipts plus acquisition and provenance inputs. |
| E548 | `libraries-engine-profile` | [R0](../acceptance.md#native-and-guest-foundation) · [R2](../acceptance.md#native-and-guest-foundation) | Match client, server, editor and worker selections to actual registered and installed services. |
| E548 | `build-module-input-hashes` | [N0-REG](../acceptance.md#native-and-guest-foundation) | Change a consumed module and then an unrelated input. Only dependent evidence loses validity. |
| E548 | `build-vendor-patches` | [R2](../acceptance.md#native-and-guest-foundation) | Verify upstream revision, patches, resulting tree and all consumed recipes including relevant audio inputs. |
| E548 | `build-offline-driver` | [N1](../acceptance.md#native-and-guest-foundation) | Run with prepared offline inputs and diagnose a missing dependency without silently changing sources. |
| E549 | `managed-dotnet-contract` | [N2](../acceptance.md#native-and-guest-foundation) | Verify managed guest toolchain and deployed runtime match the catalog and ABI. |
| E549 | `tooling-package-cache` | [N2](../acceptance.md#native-and-guest-foundation) | Validate offline compiler feed reuse, a missing pack and an incomplete cache independently of the game. |
| E549 | `managed-received-sdk-policy` | [N4](../acceptance.md#native-and-guest-foundation) | Retire the old Godot SDK assertion. Verify the native host never asks for a managed feed or SDK. |
| E550 | `validation-native-export-contract` | [R5](../acceptance.md#native-and-guest-foundation) | Compare native export contents with the explicit manifest and reject undeclared native payloads. |
| E550 | `validation-export-request` | [R5](../acceptance.md#native-and-guest-foundation) | Bind export requests to project, OS, role, version and matching template. Reject a wrong target. |
| E550 | `validation-compatibility-retention` | [R3](../acceptance.md#native-and-guest-foundation) · [COMPAT-01](../acceptance.md#release-and-compatibility) | Preserve versioned examples, supported input identities, expected results and restore points across changes. |
| E550 | `validation-host-identity` | [R5](../acceptance.md#native-and-guest-foundation) | Check actual host and executable identity and reject stale working copies. |
| E550 | `validation-matrix-lifecycle` | [R5](../acceptance.md#native-and-guest-foundation) | Exercise prepare, run, cancel, fail and clean shutdown without retaining the wrong candidate. |
| E550 | `validation-matrix-wrapper-candidate` | [R5](../acceptance.md#native-and-guest-foundation) | Ensure the launched workspace wrapper, fixture and evaluated artifact belong to the same build. |
| E550 | `validation-quality-tooling-pwsh` | [R5](../acceptance.md#native-and-guest-foundation) | Check PowerShell argument handling, expected errors, exit propagation and the pinned Windows launcher. |
| E551 | `core-scroll-boundary` | [UI-01](../acceptance.md#gameplay-editor-and-services) | Test scroll boundaries, virtualized selection and correct focus after resize. |
| E551 | `core-editor-help` | [TOOL-01](../acceptance.md#gameplay-editor-and-services) | Verify packaged help and command flags against the actual installed SDK, including failed examples. |
| E552 | `render-vulkan-boundary` | [S0](../acceptance.md#graphics) · [S6](../acceptance.md#graphics) | Check native backend selection, validated shader path and device results. Preserve a separate Metal follow-up. |
| E552 | `render-shader-cache-stress` | [S5](../acceptance.md#graphics) | Stress concurrent compilation and reads through restart, clear and late publication. Record CPU and GPU evidence separately. |
| E552 | `render-shader-cache-tsan` | [S5](../acceptance.md#graphics) | Keep the Linux-specific CPU cache race and sanitizer check. Record unavailable instrumentation as a gap. No software Vulkan requirement. |
| E553 | `addons-ownership-runtime` | [R3](../acceptance.md#native-and-guest-foundation) | Verify owner-scoped operations, shared use, revocation and rejection with unchanged peer state. |
| E553 | `addons-jolt-rollback-runtime` | [N3](../acceptance.md#native-and-guest-foundation) · [R4](../acceptance.md#native-and-guest-foundation) | Replace Jolt rollback with isolated Rapier history and correction with exactly one set of live effects. |
| E553 | `jolt-default-physics` | [R3](../acceptance.md#native-and-guest-foundation) | Check the default Rapier owner, enabled spaces and one advance per authoritative tick. |
| E553 | `physics-2d` | [R3](../acceptance.md#native-and-guest-foundation) · [R4](../acceptance.md#native-and-guest-foundation) | Exercise 2D contacts and restored pose and velocity independently of the 3D path. |
| E554 | `managed-array-dispose` | [N2](../acceptance.md#native-and-guest-foundation) | Retire CLR array disposal assumptions. Check guest copy lifetime, expiry, cancellation and exactly-once release. |
| E554 | `managed-quit-crash` | [N1](../acceptance.md#native-and-guest-foundation) · [N4](../acceptance.md#native-and-guest-foundation) | Verify graceful stop after failed startup and no surviving worker or host CLR. |
| E554 | `managed-new-project` | [N1](../acceptance.md#native-and-guest-foundation) | Create and open a blank native project and exercise a prebuilt guest without a developer installation. |
| E555 | `tooling-gde-coverage-all-rows` | [R2](../acceptance.md#native-and-guest-foundation) · [R5](../acceptance.md#native-and-guest-foundation) | Replace GDE rows with service-specific expected, selected, executed and passing inventories. Missing coverage is visible. |
| E555 | `tooling-packaged-runtime-name` | [N4](../acceptance.md#native-and-guest-foundation) | Check installed executable and guest runtime names against the current release manifest. |
| E555 | `tooling-windows-resource` | [R5](../acceptance.md#native-and-guest-foundation) | Verify actual Windows resource identity, version and branding on installed binaries. |
| E555 | `tooling-friflo-patch` | [R6](../acceptance.md#native-and-guest-foundation) | Retire the Friflo patch application test because no Friflo runtime is shipped. Check the current ECS owner instead. |
| E555 | `tooling-friflo-patch-source` | [R6](../acceptance.md#native-and-guest-foundation) | Retire old Friflo source assertions. Require provenance and patched content identity for each active local dependency. |
| E556 | `release-stage` | [R5](../acceptance.md#native-and-guest-foundation) · [N4](../acceptance.md#native-and-guest-foundation) · [R6](../acceptance.md#native-and-guest-foundation) · [N5](../acceptance.md#native-and-guest-foundation) | Inspect clean and upgraded installations for wrong targets, missing workers, stale files, misleading notices and unexpected content. |
