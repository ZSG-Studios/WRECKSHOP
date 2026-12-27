pub(super) struct TickRequest {
    pub dx: i32,
    pub x_mm: i32,
    pub contact: bool,
    pub steps: u32,
    pub hits: u32,
}

pub(super) struct TickReply {
    pub dx: i32,
    pub x_mm: i32,
    pub contact_ack: bool,
    pub steps: u32,
    pub hits: u32,
}

// The bridge supplies granted inputs and checks that the counters can advance.
pub(super) fn on_tick(request: TickRequest) -> TickReply {
    TickReply {
        dx: request.dx,
        x_mm: request.x_mm,
        contact_ack: request.contact,
        steps: request.steps + 1,
        hits: request.hits + u32::from(request.contact),
    }
}
