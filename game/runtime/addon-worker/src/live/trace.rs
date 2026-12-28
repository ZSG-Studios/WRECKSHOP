//! Best-effort worker diagnostics, separate from the framed protocol.

use crate::bindings::live::{Envelope, FaultReason, Frame};
use std::{
    fs::OpenOptions,
    io::{self, Write},
    path::PathBuf,
    sync::mpsc::{Receiver, SyncSender, sync_channel},
    thread::{self, JoinHandle},
};

const BUFFER_RECORDS: usize = 256;

enum Message {
    Completion {
        sequence: u64,
        request: u64,
        tick: u64,
        outcome: &'static str,
    },
    Finish {
        attempted: u64,
        clean_shutdown: bool,
    },
}

pub(super) struct Trace {
    queue: SyncSender<Message>,
    writer: JoinHandle<io::Result<()>>,
    attempted: u64,
}

impl Trace {
    pub(super) fn start(incarnation: u64) -> Option<Self> {
        let path = PathBuf::from(std::env::var_os("WRECKSHOP_WORKER_LOG")?);
        let (queue, records) = sync_channel(BUFFER_RECORDS);
        let writer = thread::Builder::new()
            .name("worker-trace".into())
            .spawn(move || write_trace(path, incarnation, records))
            .ok()?;
        Some(Self {
            queue,
            writer,
            attempted: 0,
        })
    }

    pub(super) fn completion(&mut self, envelope: Envelope, response: &Frame) {
        let outcome = match response {
            Frame::Reply { .. } => "reply",
            Frame::Fault { reason, .. } => match reason {
                FaultReason::Module => "module",
                FaultReason::Trap => "trap",
                FaultReason::Fuel => "fuel",
                FaultReason::Deadline => "deadline",
                FaultReason::Refused => "refused",
                FaultReason::Internal => "internal",
            },
            _ => return,
        };
        self.attempted += 1;
        // The writer observes gaps using this sequence. Never wait on disk here.
        let _ = self.queue.try_send(Message::Completion {
            sequence: self.attempted,
            request: envelope.request,
            tick: envelope.tick,
            outcome,
        });
    }

    pub(super) fn finish(self, clean_shutdown: bool) {
        // The exchange loop has returned. The supervisor still owns the process
        // stop deadline if the writer cannot finish.
        let _ = self.queue.send(Message::Finish {
            attempted: self.attempted,
            clean_shutdown,
        });
        let _ = self.writer.join();
    }
}

fn write_trace(path: PathBuf, incarnation: u64, records: Receiver<Message>) -> io::Result<()> {
    let mut output = OpenOptions::new().write(true).create_new(true).open(path)?;
    let pid = std::process::id();
    let mut written = 0;
    for message in records {
        match message {
            Message::Completion {
                sequence,
                request,
                tick,
                outcome,
            } => {
                writeln!(
                    output,
                    concat!(
                        "{{\"schemaVersion\":1,\"kind\":\"worker_completion\",",
                        "\"incarnation\":{},\"pid\":{},\"sequence\":{},\"requestId\":\"{}\",",
                        "\"requestTick\":{},\"outcome\":\"{}\"}}"
                    ),
                    incarnation, pid, sequence, request, tick, outcome
                )?;
                written += 1;
            }
            Message::Finish {
                attempted,
                clean_shutdown,
            } => {
                let dropped = attempted - written;
                let complete = clean_shutdown && dropped == 0;
                writeln!(
                    output,
                    concat!(
                        "{{\"schemaVersion\":1,\"kind\":\"worker_footer\",",
                        "\"incarnation\":{},\"pid\":{},\"attemptedRecords\":{},",
                        "\"writtenRecords\":{},\"droppedRecords\":{},\"complete\":{}}}"
                    ),
                    incarnation, pid, attempted, written, dropped, complete
                )?;
                return output.flush();
            }
        }
    }
    Ok(())
}
