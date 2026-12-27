pub const TickRequest = struct {
    dx: i32,
    x_mm: i32,
    contact: bool,
    steps: u32,
    hits: u32,
};

pub const TickReply = struct {
    dx: i32,
    x_mm: i32,
    contact_ack: bool,
    steps: u32,
    hits: u32,
};

// The bridge supplies granted inputs and checks that the counters can advance.
pub fn onTick(request: TickRequest) TickReply {
    return .{
        .dx = request.dx,
        .x_mm = request.x_mm,
        .contact_ack = request.contact,
        .steps = request.steps + 1,
        .hits = request.hits + @as(u32, @intFromBool(request.contact)),
    };
}
