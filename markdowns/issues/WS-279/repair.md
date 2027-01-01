# Repair

[Overview](README.md)

2027-01-01 · Planned after the stage and user prerequisite. No change or revision to a starter has been applied.

The SDK must own the defaults, bindings, build files, package layout, CLI-selected gameplay path and any starter build-script changes. Keep one idiomatic editable movement handler with named inputs, units and results. Do not require the author to edit ABI exports, offsets or runtime setup to complete the lesson.

Existing conformance inputs, which must remain distinct from the new starter:

| Language | Current reference files |
| --- | --- |
| Rust | [bridge.rs](../../../addons/rust/movement/shared/src/bridge.rs), [addon.rs](../../../addons/rust/movement/shared/src/addon.rs) |
| C | [bridge.c](../../../addons/c/movement/shared/src/bridge.c), [addon.c](../../../addons/c/movement/shared/src/addon.c) |
| C++ | [bridge.cpp](../../../addons/cpp/movement/shared/src/bridge.cpp), [addon.cpp](../../../addons/cpp/movement/shared/src/addon.cpp) |
| Zig | [bridge.zig](../../../addons/zig/movement/shared/src/bridge.zig), [addon.zig](../../../addons/zig/movement/shared/src/addon.zig) |
| Luau | [addon.luau](../../../addons/luau/movement/shared/src/addon.luau) |
| AssemblyScript | [addon.ts](../../../addons/assemblyscript/movement/shared/src/addon.ts) |
| Odin | [addon.odin](../../../addons/odin/movement/shared/src/addon.odin) |
| C3 | [addon.c3](../../../addons/c3/movement/shared/src/addon.c3) |
| C# | [FeatureChecks.cs](../../../addons/csharp/movement/shared/src/FeatureChecks.cs), [MovementRule.cs](../../../addons/csharp/movement/shared/src/Gameplay/MovementRule.cs) and [addon project](../../../addons/csharp/movement/shared/src/Wreck.Addon.csproj) |

## Proposed SDK starter and explicit exchange sketches

The sources linked above are the **current conformance examples**. The code below is the **proposed starter design**, with provisional names and shapes. In each language the high-level example is the creator's one editable handler. The low-level example invokes that same handler on a checked request and sends the resulting reply to the checked encoder. No SDK API or implementation is asserted here.

A valid tick contains the existing ABI v2 direction, signed position in millimetres, step and hit counters, and begin-contact flag. The SDK validates the request and available counter range before either path invokes the rule. The reply constructor copies the original direction and position unchanged, stores the two new counts and sets acknowledgement only for begin-contact. It does not apply a gameplay rule. With four steps and one hit, these examples produce five steps and two hits on begin-contact, or five steps and one hit on a quiet step. Both paths refuse invalid inputs without changing state or caller output.

### Rust

**High-level creator default**

~~~rust
fn on_movement(tick: &MovementTick) -> MovementReply {
    let steps = tick.steps + 1;
    let hits = tick.hits + u32::from(tick.begin_contact);
    MovementReply::from_tick(tick, steps, hits, tick.begin_contact)
}
~~~

**Low-level explicit exchange**

~~~rust
let tick = decode_request(input)?;
let reply = on_movement(&tick);
encode_reply_checked(&reply, output)?;
~~~

### C

**High-level creator default**

~~~c
movement_reply on_movement(const movement_tick *tick) {
    uint32_t steps = tick->steps + 1;
    uint32_t hits = tick->hits + (tick->begin_contact ? 1u : 0u);
    return movement_reply_from_tick(tick, steps, hits, tick->begin_contact);
}
~~~

**Low-level explicit exchange**

~~~c
movement_tick tick;
movement_status status = decode_request(input, &tick);
if (status != MOVEMENT_OK) return status;
movement_reply reply = on_movement(&tick);
return encode_reply_checked(&reply, output);
~~~

### C++

**High-level creator default**

~~~cpp
MovementReply on_movement(const MovementTick& tick) {
    const auto steps = tick.steps + 1u;
    const auto hits = tick.hits + (tick.begin_contact ? 1u : 0u);
    return MovementReply::from_tick(tick, steps, hits, tick.begin_contact);
}
~~~

**Low-level explicit exchange**

~~~cpp
const auto tick = decode_request(input);
if (!tick) return std::unexpected(tick.error());
const auto reply = on_movement(*tick);
return encode_reply_checked(reply, output);
~~~

### Zig

**High-level creator default**

~~~zig
fn onMovement(tick: MovementTick) MovementReply {
    const steps = tick.steps + 1;
    const hits = tick.hits + @as(u32, @intFromBool(tick.begin_contact));
    return MovementReply.fromTick(tick, steps, hits, tick.begin_contact);
}
~~~

**Low-level explicit exchange**

~~~zig
const tick = try decodeRequest(input);
const reply = onMovement(tick);
try encodeReplyChecked(reply, output);
~~~

### Luau

**High-level creator default**

~~~lua
local function onMovement(tick: MovementTick): MovementReply
    local steps = tick.steps + 1
    local hits = tick.hits + (if tick.beginContact then 1 else 0)
    return movementReplyFromTick(tick, steps, hits, tick.beginContact)
end
~~~

**Low-level explicit exchange**

~~~lua
local tick, err = decodeRequest(input)
if tick == nil then
    return nil, err
end
local reply = onMovement(tick)
return encodeReplyChecked(reply, output)
~~~

### AssemblyScript

**High-level creator default**

~~~ts
function onMovement(tick: MovementTick): MovementReply {
    const steps: u32 = tick.steps + 1;
    const hits: u32 = tick.hits + (tick.beginContact ? 1 : 0);
    return MovementReply.fromTick(tick, steps, hits, tick.beginContact);
}
~~~

**Low-level explicit exchange**

~~~ts
const decoded = decodeRequest(input);
if (!decoded.ok) return decoded.error;
const reply = onMovement(decoded.tick);
return encodeReplyChecked(reply, output);
~~~

### Odin

**High-level creator default**

~~~odin
on_movement :: proc(tick: Movement_Tick) -> Movement_Reply {
    steps := tick.steps + 1
    hits := tick.hits
    if tick.begin_contact {
        hits += 1
    }
    return movement_reply_from_tick(tick, steps, hits, tick.begin_contact)
}
~~~

**Low-level explicit exchange**

~~~odin
tick, err := decode_request(input)
if err != .None {
    return err
}
reply := on_movement(tick)
return encode_reply_checked(reply, output)
~~~

### C3

**High-level creator default**

~~~c
fn MovementReply on_movement(MovementTick tick) {
    uint steps = tick.steps + 1;
    uint hits = tick.hits + (tick.begin_contact ? 1 : 0);
    return movement_reply_from_tick(tick, steps, hits, tick.begin_contact);
}
~~~

**Low-level explicit exchange**

~~~c
MovementTick tick = decode_request(input)!;
MovementReply reply = on_movement(tick);
return encode_reply_checked(reply, output);
~~~

### C#

**High-level creator default**

~~~csharp
static MovementReply OnMovement(in MovementTick tick)
{
    uint steps = tick.Steps + 1;
    uint hits = tick.Hits + (tick.BeginContact ? 1u : 0u);
    return MovementReply.FromTick(in tick, steps, hits, tick.BeginContact);
}
~~~

**Low-level explicit exchange**

~~~csharp
if (!TryDecodeRequest(input, out var tick, out var error))
    return error;
var reply = OnMovement(in tick);
return EncodeReplyChecked(in reply, output);
~~~

The low-level API uses named fields and SDK-provided checked decoding and encoding. Keep ownership and errors clear. Avoid memorized offsets, unsafe casts, repeated author-written validation, implicit capability changes and undisclosed allocations or copies. Publish the entry point, types, ownership, units and corrective diagnostics where an unaided reader can find them through the starter's normal project layout.
