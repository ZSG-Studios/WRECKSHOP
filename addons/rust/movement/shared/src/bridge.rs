#![no_std]

mod addon;

use core::mem::size_of;
use core::panic::PanicInfo;
use core::ptr::{addr_of_mut, read_unaligned, write_unaligned};

const WRECK_ABI_VERSION: u32 = 2;
const WRECK_MOVE: u32 = 1;
const WRECK_READ_X: u32 = 2;
const WRECK_CONTACT: u32 = 4;
const WRECK_ALL: u32 = WRECK_MOVE | WRECK_READ_X | WRECK_CONTACT;
const WIRE_BYTES: u32 = 48;
const CAPACITY: usize = 64;

#[repr(C)]
struct Request {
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
}

#[repr(C)]
struct Reply {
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
}

const _: [(); WIRE_BYTES as usize] = [(); size_of::<Request>()];
const _: [(); WIRE_BYTES as usize] = [(); size_of::<Reply>()];

static mut SCRATCH: [u8; CAPACITY] = [0; CAPACITY];

#[panic_handler]
fn panic(_info: &PanicInfo<'_>) -> ! {
    core::arch::wasm32::unreachable()
}

fn valid(request: &Request) -> bool {
    request.bytes == WIRE_BYTES
        && request.version == WRECK_ABI_VERSION
        && request.owner != 0
        && request.generation != 0
        && request.sequence != 0
        && request.caps & !WRECK_ALL == 0
        && (-1..=1).contains(&request.dx)
        && (-9000..=9000).contains(&request.x_mm)
        && request.contact <= 1
        && request.reserved == 0
        && request.hits <= request.steps
        && request.steps < u32::MAX
        && (request.caps & WRECK_MOVE != 0 || request.dx == 0)
        && (request.caps & WRECK_READ_X != 0 || request.x_mm == 0)
        && (request.caps & WRECK_CONTACT != 0 || request.contact == 0)
}

#[no_mangle]
pub extern "C" fn wreck_buffer() -> u32 {
    addr_of_mut!(SCRATCH) as u32
}

#[no_mangle]
pub extern "C" fn wreck_exchange(bytes: u32) -> u32 {
    if bytes != WIRE_BYTES {
        return 0;
    }

    let scratch = addr_of_mut!(SCRATCH);
    // The instance is called serially. The fixed scratch is large enough, all
    // integer representations are valid, and wasm32 stores them little-endian.
    let request = unsafe { read_unaligned(scratch.cast::<Request>()) };
    if !valid(&request) {
        return 0;
    }

    let tick = addon::on_tick(addon::TickRequest {
        dx: request.dx,
        x_mm: request.x_mm,
        contact: request.contact != 0,
        steps: request.steps,
        hits: request.hits,
    });
    let reply = Reply {
        bytes: request.bytes,
        version: request.version,
        owner: request.owner,
        generation: request.generation,
        sequence: request.sequence,
        actions: request.caps,
        dx: tick.dx,
        observed_x_mm: tick.x_mm,
        steps: tick.steps,
        hits: tick.hits,
        contact_ack: u32::from(tick.contact_ack),
        reserved: 0,
    };
    // The same scratch holds the reply. No Rust reference to it escapes.
    unsafe { write_unaligned(scratch.cast::<Reply>(), reply) };
    WIRE_BYTES
}
