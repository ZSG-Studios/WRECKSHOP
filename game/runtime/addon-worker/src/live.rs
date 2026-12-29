//! The live worker owns guest stores and exchanges frames on its stdio pipes.

mod trace;

use crate::{
    bindings::{
        WIRE_BYTES,
        live::{
            FaultReason, Frame, Handshake, Load, Profile as WireProfile, Session, VERSION,
            read_frame, write_frame,
        },
    },
    guest::{Fault, Guest, OpenError, Outcome, Profile, Runtime},
};
use sha2::{Digest, Sha256};
use std::{
    collections::BTreeMap,
    fs::File,
    io::{self, Read, Write},
};
use trace::Trace;
use wasmtime::Trap;

struct PendingModule {
    load: Load,
    bytes: Vec<u8>,
}

enum Instance {
    Loading(PendingModule),
    Loaded(Guest),
}

fn invalid(message: &'static str) -> io::Error {
    io::Error::new(io::ErrorKind::InvalidData, message)
}

fn build_identity() -> io::Result<[u8; 32]> {
    let mut file = File::open(std::env::current_exe()?)?;
    let mut hash = Sha256::new();
    let mut buffer = [0; 8192];
    loop {
        let count = file.read(&mut buffer)?;
        if count == 0 {
            return Ok(hash.finalize().into());
        }
        hash.update(&buffer[..count]);
    }
}

pub(crate) fn run() -> io::Result<()> {
    let build = build_identity()?;
    serve(&mut io::stdin().lock(), &mut io::stdout().lock(), build)
}

fn serve(input: &mut impl Read, output: &mut impl Write, build: [u8; 32]) -> io::Result<()> {
    let hello = read_frame(input)?;
    let Frame::Hello(Handshake { incarnation, .. }) = hello else {
        return Err(invalid("expected live worker hello"));
    };
    let expected = Handshake {
        version: VERSION,
        build,
        incarnation,
    };
    let mut session = Session::new(expected);
    session.host(&hello)?;

    let runtime =
        Runtime::new().map_err(|_| io::Error::other("live guest runtime startup failed"))?;
    send(&mut session, output, Frame::Ready(expected))?;
    let mut trace = Trace::start(incarnation);
    let result = exchange_loop(input, output, &runtime, &mut session, &mut trace);
    if let Some(trace) = trace {
        trace.finish(result.is_ok());
    }
    result
}

fn exchange_loop(
    input: &mut impl Read,
    output: &mut impl Write,
    runtime: &Runtime,
    session: &mut Session,
    trace: &mut Option<Trace>,
) -> io::Result<()> {
    let mut instances = BTreeMap::new();

    loop {
        let frame = read_frame(input)?;
        session.host(&frame)?;
        let response = match frame {
            Frame::Load(load) => {
                instances.insert(
                    load.instance,
                    Instance::Loading(PendingModule {
                        load,
                        bytes: Vec::new(),
                    }),
                );
                continue;
            }
            Frame::Chunk { instance, bytes } => {
                let Some(Instance::Loading(module)) = instances.get_mut(&instance) else {
                    return Err(invalid("live module was not loading"));
                };
                module.bytes.extend_from_slice(&bytes);
                if module.bytes.len() < module.load.length as usize {
                    continue;
                }
                let module = PendingModule {
                    load: module.load,
                    bytes: std::mem::take(&mut module.bytes),
                };
                match open(runtime, &module) {
                    Ok(guest) => {
                        instances.insert(instance, Instance::Loaded(guest));
                        Frame::Loaded {
                            instance,
                            digest: module.load.digest,
                        }
                    }
                    Err(reason) => {
                        instances.remove(&instance);
                        Frame::Fault {
                            instance,
                            request: None,
                            reason,
                        }
                    }
                }
            }
            Frame::Exchange { envelope, record } => {
                let instance = envelope.instance;
                let Some(Instance::Loaded(guest)) = instances.remove(&instance) else {
                    return Err(invalid("live guest was not loaded"));
                };
                let response = match guest.exchange(&record, WIRE_BYTES) {
                    Ok((guest, Outcome::Reply(record))) => {
                        instances.insert(instance, Instance::Loaded(guest));
                        Frame::Reply { envelope, record }
                    }
                    outcome => Frame::Fault {
                        instance,
                        request: Some(envelope.request),
                        reason: match outcome {
                            Ok(_) => FaultReason::Refused,
                            Err(error) => fault_reason(error),
                        },
                    },
                };
                if let Some(trace) = trace {
                    trace.completion(envelope, &record, &response);
                }
                response
            }
            Frame::Unload { instance } => {
                instances.remove(&instance);
                continue;
            }
            Frame::Shutdown => return Ok(()),
            _ => return Err(invalid("unexpected live worker frame")),
        };
        send(session, output, response)?;
    }
}

fn send(session: &mut Session, output: &mut impl Write, frame: Frame) -> io::Result<()> {
    session.worker(&frame)?;
    write_frame(output, &frame)
}

fn open(runtime: &Runtime, module: &PendingModule) -> Result<Guest, FaultReason> {
    let digest: [u8; 32] = Sha256::digest(&module.bytes).into();
    if digest != module.load.digest {
        return Err(FaultReason::Module);
    }
    let compiled = runtime
        .compile(&module.bytes)
        .map_err(|_| FaultReason::Module)?;
    let profile = match module.load.profile {
        WireProfile::Direct => Profile::Direct,
    };
    // The existing runtime budgets apply until the live limit policy is reviewed.
    runtime
        .open(&compiled, profile, &[])
        .map_err(|error| match error {
            OpenError::Call { fault, .. } => fault_reason(fault),
            _ => FaultReason::Module,
        })
}

fn fault_reason(fault: Fault) -> FaultReason {
    match fault {
        Fault::Trap(Trap::OutOfFuel) => FaultReason::Fuel,
        Fault::Trap(Trap::Interrupt) => FaultReason::Deadline,
        Fault::Trap(_) => FaultReason::Trap,
        Fault::BadLength(_) | Fault::AlteredRequest => FaultReason::Refused,
        Fault::Host(_) => FaultReason::Internal,
    }
}
