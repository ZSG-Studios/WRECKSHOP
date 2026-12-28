//! Private protocol for a matched host and live worker. The public ABI is the
//! unchanged record inside Exchange and Reply. Transport, timers, guest policy
//! and the decision to commit a result belong to the endpoints.
use super::Record;
use std::{collections::BTreeMap, io};

mod codec;
pub(crate) use codec::{read_frame, write_frame};

pub(crate) const VERSION: u32 = 1;
/// Length on the wire includes the tag but excludes the four-byte prefix.
pub(crate) const MAX_FRAME_BYTES: usize = 64 * 1024;
pub(crate) const MAX_CHUNK_BYTES: usize = MAX_FRAME_BYTES - 1 - 8;
pub(crate) const MAX_MODULE_BYTES: usize = 64 * 1024 * 1024;

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(crate) struct Handshake {
    pub(crate) version: u32,
    pub(crate) build: [u8; 32],
    pub(crate) incarnation: u64,
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(crate) struct Envelope {
    pub(crate) incarnation: u64,
    pub(crate) instance: u64,
    pub(crate) owner: u32,
    pub(crate) generation: u32,
    pub(crate) request: u64,
    pub(crate) session: u64,
    pub(crate) tick: u64,
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
#[repr(u8)]
pub(crate) enum Profile {
    Direct = 1,
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(crate) struct Load {
    pub(crate) instance: u64,
    pub(crate) digest: [u8; 32],
    pub(crate) length: u32,
    pub(crate) profile: Profile,
    pub(crate) fuel: u64,
    pub(crate) epochs: u64,
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
#[repr(u8)]
pub(crate) enum FaultReason {
    Module = 1,
    Trap = 2,
    Fuel = 3,
    Deadline = 4,
    Refused = 5,
    Internal = 6,
}

#[derive(Clone, Debug, Eq, PartialEq)]
pub(crate) enum Frame {
    Hello(Handshake),
    Ready(Handshake),
    Load(Load),
    Chunk {
        instance: u64,
        bytes: Vec<u8>,
    },
    Loaded {
        instance: u64,
        digest: [u8; 32],
    },
    Exchange {
        envelope: Envelope,
        record: Record,
    },
    Reply {
        envelope: Envelope,
        record: Record,
    },
    Fault {
        instance: u64,
        request: Option<u64>,
        reason: FaultReason,
    },
    Unload {
        instance: u64,
    },
    Shutdown,
}

fn invalid(reason: &'static str) -> io::Error {
    io::Error::new(io::ErrorKind::InvalidData, reason)
}

#[derive(Debug)]
enum Instance {
    Loading { remaining: usize, digest: [u8; 32] },
    Idle,
    Pending { envelope: Envelope, sequence: u32 },
}

#[derive(Debug)]
enum Phase {
    Hello,
    Ready,
    Running,
    Closed,
}

/// One instance of this tracker per endpoint and worker incarnation. Observe
/// frames in pipe order. A protocol error ends the connection. The host drops
/// expired completions and frames from old pipes before advancing this state.
#[derive(Debug)]
pub(crate) struct Session {
    expected: Handshake,
    phase: Phase,
    instances: BTreeMap<u64, Instance>,
}

impl Session {
    pub(crate) fn new(expected: Handshake) -> Self {
        Self {
            expected,
            phase: Phase::Hello,
            instances: BTreeMap::new(),
        }
    }

    /// A frame originating at the host, whether being sent or received.
    pub(crate) fn host(&mut self, frame: &Frame) -> io::Result<()> {
        match (&self.phase, frame) {
            (Phase::Hello, Frame::Hello(h)) if h.version == VERSION && *h == self.expected => {
                self.phase = Phase::Ready;
            }
            (Phase::Running, Frame::Load(load)) => {
                let remaining = load.length as usize;
                if !(1..=MAX_MODULE_BYTES).contains(&remaining)
                    || self.instances.contains_key(&load.instance)
                {
                    return Err(invalid("invalid or duplicate load"));
                }
                self.instances.insert(
                    load.instance,
                    Instance::Loading {
                        remaining,
                        digest: load.digest,
                    },
                );
            }
            (Phase::Running, Frame::Chunk { instance, bytes }) => {
                let Some(Instance::Loading { remaining, .. }) = self.instances.get_mut(instance)
                else {
                    return Err(invalid("chunk without load"));
                };
                if bytes.is_empty() || bytes.len() > MAX_CHUNK_BYTES || bytes.len() > *remaining {
                    return Err(invalid("invalid chunk length"));
                }
                *remaining -= bytes.len();
            }
            (Phase::Running, Frame::Exchange { envelope, record }) => {
                let Some(state @ Instance::Idle) = self.instances.get_mut(&envelope.instance)
                else {
                    return Err(invalid("instance not idle"));
                };
                if envelope.incarnation != self.expected.incarnation
                    || (envelope.owner, envelope.generation) != (record[2], record[3])
                {
                    return Err(invalid("exchange identity mismatch"));
                }
                *state = Instance::Pending {
                    envelope: *envelope,
                    sequence: record[4],
                };
            }
            (Phase::Running, Frame::Unload { instance }) => {
                if self.instances.remove(instance).is_none() {
                    return Err(invalid("unknown instance"));
                }
            }
            (Phase::Running, Frame::Shutdown) => {
                self.instances.clear();
                self.phase = Phase::Closed;
            }
            _ => return Err(invalid("unexpected host frame")),
        }
        Ok(())
    }

    /// A frame originating at the worker. Loaded follows verification and
    /// initialization by the worker. Correlation alone never commits a reply.
    pub(crate) fn worker(&mut self, frame: &Frame) -> io::Result<()> {
        match (&self.phase, frame) {
            (Phase::Ready, Frame::Ready(h)) if *h == self.expected => self.phase = Phase::Running,
            (Phase::Running, Frame::Loaded { instance, digest }) => {
                if !matches!(self.instances.get(instance), Some(Instance::Loading {remaining:0,digest:want}) if want == digest)
                {
                    return Err(invalid("incomplete or mismatched load"));
                }
                self.instances.insert(*instance, Instance::Idle);
            }
            (Phase::Running, Frame::Reply { envelope, record }) => {
                let Some(Instance::Pending {
                    envelope: sent,
                    sequence,
                }) = self.instances.get(&envelope.instance)
                else {
                    return Err(invalid("reply without request"));
                };
                if sent != envelope
                    || (record[2], record[3], record[4]) != (sent.owner, sent.generation, *sequence)
                {
                    return Err(invalid("reply identity mismatch"));
                }
                self.instances.insert(envelope.instance, Instance::Idle);
            }
            (
                Phase::Running,
                Frame::Fault {
                    instance, request, ..
                },
            ) => {
                match (self.instances.get(instance), request) {
                    (Some(Instance::Loading { .. }), None) => {}
                    (Some(Instance::Pending { envelope, .. }), Some(id))
                        if *id == envelope.request => {}
                    _ => return Err(invalid("unmatched fault")),
                }
                self.instances.remove(instance);
            }
            _ => return Err(invalid("unexpected worker frame")),
        }
        Ok(())
    }

    pub(crate) fn expire(&mut self, instance: u64, request: u64) -> bool {
        if matches!(self.instances.get(&instance), Some(Instance::Pending {envelope,..}) if envelope.request == request)
        {
            self.instances.insert(instance, Instance::Idle);
            true
        } else {
            false
        }
    }
}

#[cfg(test)]
mod tests;
