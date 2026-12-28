//! All integers are little endian. Read the tag and check its exact size
//! before reading the body. Only module chunks have a variable length.
use super::super::WIRE_BYTES;
use super::{
    Envelope, FaultReason, Frame, Handshake, Load, MAX_CHUNK_BYTES, MAX_FRAME_BYTES,
    MAX_MODULE_BYTES, Profile, invalid,
};
use std::io::{self, Read, Write};

const EXCHANGE_LEN: usize = 1 + 48 + WIRE_BYTES as usize;

fn take<const N: usize>(input: &mut impl Read) -> io::Result<[u8; N]> {
    let mut bytes = [0; N];
    input.read_exact(&mut bytes)?;
    Ok(bytes)
}

fn word(input: &mut impl Read) -> io::Result<u32> {
    Ok(u32::from_le_bytes(take(input)?))
}

fn wide(input: &mut impl Read) -> io::Result<u64> {
    Ok(u64::from_le_bytes(take(input)?))
}

fn module_length(length: u32) -> io::Result<u32> {
    if (1..=MAX_MODULE_BYTES).contains(&(length as usize)) {
        Ok(length)
    } else {
        Err(invalid("invalid module length"))
    }
}

pub(crate) fn read_frame(input: &mut impl Read) -> io::Result<Frame> {
    let len = word(input)? as usize;
    if !(1..=MAX_FRAME_BYTES).contains(&len) {
        return Err(invalid("invalid frame length"));
    }
    let [tag] = take::<1>(input)?;
    Ok(match (tag, len) {
        (1 | 2, 45) => {
            let handshake = Handshake {
                version: word(input)?,
                build: take(input)?,
                incarnation: wide(input)?,
            };
            if tag == 1 {
                Frame::Hello(handshake)
            } else {
                Frame::Ready(handshake)
            }
        }
        (3, 62) => Frame::Load(Load {
            instance: wide(input)?,
            digest: take(input)?,
            length: module_length(word(input)?)?,
            profile: match take::<1>(input)? {
                [1] => Profile::Direct,
                _ => return Err(invalid("unknown guest profile")),
            },
            fuel: wide(input)?,
            epochs: wide(input)?,
        }),
        (4, 10..=MAX_FRAME_BYTES) => {
            let instance = wide(input)?;
            let mut bytes = vec![0; len - 9];
            input.read_exact(&mut bytes)?;
            Frame::Chunk { instance, bytes }
        }
        (5, 41) => Frame::Loaded {
            instance: wide(input)?,
            digest: take(input)?,
        },
        (6 | 7, EXCHANGE_LEN) => {
            // Read the tick payload once even when the pipe is unbuffered.
            let body = take::<{ EXCHANGE_LEN - 1 }>(input)?;
            let input = &mut body.as_slice();
            let envelope = Envelope {
                incarnation: wide(input)?,
                instance: wide(input)?,
                owner: word(input)?,
                generation: word(input)?,
                request: wide(input)?,
                session: wide(input)?,
                tick: wide(input)?,
            };
            let mut record = [0; 12];
            for value in &mut record {
                *value = word(input)?;
            }
            if tag == 6 {
                Frame::Exchange { envelope, record }
            } else {
                Frame::Reply { envelope, record }
            }
        }
        (8, 19) => {
            let instance = wide(input)?;
            let request = match (take::<1>(input)?, wide(input)?) {
                ([0], 0) => None,
                ([1], id) => Some(id),
                _ => return Err(invalid("invalid fault request")),
            };
            let reason = match take::<1>(input)? {
                [1] => FaultReason::Module,
                [2] => FaultReason::Trap,
                [3] => FaultReason::Fuel,
                [4] => FaultReason::Deadline,
                [5] => FaultReason::Refused,
                [6] => FaultReason::Internal,
                _ => return Err(invalid("unknown fault reason")),
            };
            Frame::Fault {
                instance,
                request,
                reason,
            }
        }
        (9, 9) => Frame::Unload {
            instance: wide(input)?,
        },
        (10, 1) => Frame::Shutdown,
        _ => return Err(invalid("unknown frame or wrong length")),
    })
}

pub(crate) fn write_frame(output: &mut impl Write, frame: &Frame) -> io::Result<()> {
    // Keep fixed frames in one write. Chunk bytes already have an owner.
    let mut storage = [0u8; 4 + EXCHANGE_LEN];
    let mut buf = io::Cursor::new(&mut storage[..]);
    buf.set_position(4);
    let mut tail: &[u8] = &[];
    match frame {
        Frame::Hello(h) | Frame::Ready(h) => {
            buf.write_all(&[if matches!(frame, Frame::Hello(_)) {
                1
            } else {
                2
            }])?;
            buf.write_all(&h.version.to_le_bytes())?;
            buf.write_all(&h.build)?;
            buf.write_all(&h.incarnation.to_le_bytes())?;
        }
        Frame::Load(l) => {
            buf.write_all(&[3])?;
            buf.write_all(&l.instance.to_le_bytes())?;
            buf.write_all(&l.digest)?;
            buf.write_all(&module_length(l.length)?.to_le_bytes())?;
            buf.write_all(&[l.profile as u8])?;
            buf.write_all(&l.fuel.to_le_bytes())?;
            buf.write_all(&l.epochs.to_le_bytes())?;
        }
        Frame::Chunk { instance, bytes } => {
            if !(1..=MAX_CHUNK_BYTES).contains(&bytes.len()) {
                return Err(invalid("invalid chunk length"));
            }
            buf.write_all(&[4])?;
            buf.write_all(&instance.to_le_bytes())?;
            tail = bytes;
        }
        Frame::Loaded { instance, digest } => {
            buf.write_all(&[5])?;
            buf.write_all(&instance.to_le_bytes())?;
            buf.write_all(digest)?;
        }
        Frame::Exchange {
            envelope: e,
            record,
        }
        | Frame::Reply {
            envelope: e,
            record,
        } => {
            buf.write_all(&[if matches!(frame, Frame::Exchange { .. }) {
                6
            } else {
                7
            }])?;
            buf.write_all(&e.incarnation.to_le_bytes())?;
            buf.write_all(&e.instance.to_le_bytes())?;
            buf.write_all(&e.owner.to_le_bytes())?;
            buf.write_all(&e.generation.to_le_bytes())?;
            buf.write_all(&e.request.to_le_bytes())?;
            buf.write_all(&e.session.to_le_bytes())?;
            buf.write_all(&e.tick.to_le_bytes())?;
            for value in record {
                buf.write_all(&value.to_le_bytes())?;
            }
        }
        Frame::Fault {
            instance,
            request,
            reason,
        } => {
            buf.write_all(&[8])?;
            buf.write_all(&instance.to_le_bytes())?;
            buf.write_all(&[u8::from(request.is_some())])?;
            buf.write_all(&request.unwrap_or_default().to_le_bytes())?;
            buf.write_all(&[*reason as u8])?;
        }
        Frame::Unload { instance } => {
            buf.write_all(&[9])?;
            buf.write_all(&instance.to_le_bytes())?;
        }
        Frame::Shutdown => buf.write_all(&[10])?,
    }
    let end = buf.position() as usize;
    storage[..4].copy_from_slice(&((end - 4 + tail.len()) as u32).to_le_bytes());
    output.write_all(&storage[..end])?;
    output.write_all(tail)?;
    output.flush()
}
