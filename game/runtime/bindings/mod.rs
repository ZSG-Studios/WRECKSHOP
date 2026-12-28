//! Host-side types for the movement ABI in sdk/abi/abi.h.
pub(crate) const WIRE_BYTES: u32 = 48;
pub(crate) type Record = [u32; 12];

pub(crate) mod live;
