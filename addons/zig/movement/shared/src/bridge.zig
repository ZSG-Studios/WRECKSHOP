const addon = @import("addon.zig");

// Wire layouts mirror sdk/abi/abi.h. The guest target is little-endian wasm32.
const version: u32 = 2;
const move: u32 = 1;
const read_x: u32 = 2;
const contact_event: u32 = 4;
const all_caps = move | read_x | contact_event;
const wire_bytes = 48;

const Request = extern struct {
    bytes: u32,
    version: u32,
    owner: u32,
    generation: u32,
    sequence: u32,
    caps: u32,
    x_mm: i32,
    dx: i32,
    contact: u32,
    steps: u32,
    hits: u32,
    reserved: u32,
};

const Reply = extern struct {
    bytes: u32,
    version: u32,
    owner: u32,
    generation: u32,
    sequence: u32,
    actions: u32,
    dx: i32,
    observed_x_mm: i32,
    steps: u32,
    hits: u32,
    contact_ack: u32,
    reserved: u32,
};

comptime {
    if (@sizeOf(Request) != wire_bytes or @sizeOf(Reply) != wire_bytes or
        @alignOf(Request) != 4 or @alignOf(Reply) != 4 or
        @offsetOf(Request, "x_mm") != 24 or @offsetOf(Request, "dx") != 28 or
        @offsetOf(Reply, "dx") != 24 or @offsetOf(Reply, "observed_x_mm") != 28)
    {
        @compileError("WRECKSHOP ABI record layout mismatch");
    }
}

var scratch: [64]u8 align(4) = @splat(0);

fn valid(request: Request) bool {
    return request.bytes == wire_bytes and request.version == version and
        request.owner != 0 and request.generation != 0 and request.sequence != 0 and
        (request.caps & ~all_caps) == 0 and
        request.dx >= -1 and request.dx <= 1 and
        request.x_mm >= -9000 and request.x_mm <= 9000 and
        request.contact <= 1 and request.reserved == 0 and
        request.hits <= request.steps and request.steps != 0xffffffff and
        ((request.caps & move) != 0 or request.dx == 0) and
        ((request.caps & read_x) != 0 or request.x_mm == 0) and
        ((request.caps & contact_event) != 0 or request.contact == 0);
}

export fn wreck_buffer() u32 {
    return @intCast(@intFromPtr(&scratch));
}

export fn wreck_exchange(bytes: u32) u32 {
    if (bytes != wire_bytes) return 0;

    const input: *const Request = @ptrCast(&scratch);
    const request = input.*;
    if (!valid(request)) return 0;

    const tick = addon.onTick(.{
        .dx = request.dx,
        .x_mm = request.x_mm,
        .contact = request.contact != 0,
        .steps = request.steps,
        .hits = request.hits,
    });
    const output: *Reply = @ptrCast(&scratch);
    output.* = .{
        .bytes = request.bytes,
        .version = request.version,
        .owner = request.owner,
        .generation = request.generation,
        .sequence = request.sequence,
        .actions = request.caps,
        .dx = tick.dx,
        .observed_x_mm = tick.x_mm,
        .steps = tick.steps,
        .hits = tick.hits,
        .contact_ack = @intFromBool(tick.contact_ack),
        .reserved = 0,
    };
    return wire_bytes;
}
