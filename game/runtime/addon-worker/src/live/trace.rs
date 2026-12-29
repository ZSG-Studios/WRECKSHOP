//! Best-effort worker diagnostics, separate from the framed protocol.

use crate::bindings::{
    Record,
    live::{Envelope, FaultReason, Frame},
};
use std::{
    fs::OpenOptions,
    io::{self, Write},
    path::PathBuf,
    sync::mpsc::{Receiver, SyncSender, sync_channel},
    thread::{self, JoinHandle},
};

const BUFFER_RECORDS: usize = 256;

#[derive(Clone, Copy)]
struct ReplyObservation {
    request_x_mm: i32,
    request_contact: u32,
    direction: i32,
    steps: u32,
    hits: u32,
    contact_ack: u32,
}

enum Message {
    Completion {
        sequence: u64,
        request: u64,
        tick: u64,
        outcome: &'static str,
        reply: Option<ReplyObservation>,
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

    pub(super) fn completion(&mut self, envelope: Envelope, request: &Record, response: &Frame) {
        let (outcome, reply) = match response {
            Frame::Reply { record, .. } => {
                // Public WreckRequest and WreckReply v2 words for this exchange.
                let reply = ReplyObservation {
                    request_x_mm: request[6] as i32,
                    request_contact: request[8],
                    direction: record[6] as i32,
                    steps: record[8],
                    hits: record[9],
                    contact_ack: record[10],
                };
                ("reply", Some(reply))
            }
            Frame::Fault { reason, .. } => (
                match reason {
                    FaultReason::Module => "module",
                    FaultReason::Trap => "trap",
                    FaultReason::Fuel => "fuel",
                    FaultReason::Deadline => "deadline",
                    FaultReason::Refused => "refused",
                    FaultReason::Internal => "internal",
                },
                None,
            ),
            _ => return,
        };
        self.attempted += 1;
        // The writer observes gaps using this sequence. Never wait on disk here.
        let _ = self.queue.try_send(Message::Completion {
            sequence: self.attempted,
            request: envelope.request,
            tick: envelope.tick,
            outcome,
            reply,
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
    write_records(&mut output, incarnation, std::process::id(), records)
}

fn write_records(
    output: &mut impl Write,
    incarnation: u64,
    pid: u32,
    records: impl IntoIterator<Item = Message>,
) -> io::Result<()> {
    let mut written = 0;
    for message in records {
        match message {
            Message::Completion {
                sequence,
                request,
                tick,
                outcome,
                reply,
            } => {
                emit_record(output, |record| {
                    write!(
                        record,
                        concat!(
                            "{{\"schemaVersion\":1,\"kind\":\"worker_completion\",",
                            "\"incarnation\":{},\"pid\":{},\"sequence\":{},\"requestId\":\"{}\",",
                            "\"requestTick\":{},\"outcome\":\"{}\""
                        ),
                        incarnation, pid, sequence, request, tick, outcome
                    )?;
                    if let Some(reply) = reply {
                        write!(
                            record,
                            concat!(
                                ",\"direction\":{},\"steps\":{},\"hits\":{},\"contactAck\":{},",
                                "\"requestXmm\":{},\"requestContact\":{}"
                            ),
                            reply.direction,
                            reply.steps,
                            reply.hits,
                            reply.contact_ack,
                            reply.request_x_mm,
                            reply.request_contact
                        )?;
                    }
                    writeln!(record, "}}")
                })?;
                written += 1;
            }
            Message::Finish {
                attempted,
                clean_shutdown,
            } => {
                let dropped = attempted - written;
                let complete = clean_shutdown && dropped == 0;
                emit_record(output, |record| {
                    writeln!(
                        record,
                        concat!(
                            "{{\"schemaVersion\":1,\"kind\":\"worker_footer\",",
                            "\"incarnation\":{},\"pid\":{},\"attemptedRecords\":{},",
                            "\"writtenRecords\":{},\"droppedRecords\":{},\"complete\":{}}}"
                        ),
                        incarnation, pid, attempted, written, dropped, complete
                    )
                })?;
                return output.flush();
            }
        }
    }
    Ok(())
}

// Includes the newline. Even the widest numeric reply fits within this bound.
const MAX_RECORD_BYTES: usize = 384;

fn emit_record(
    output: &mut impl Write,
    format: impl FnOnce(&mut io::Cursor<&mut [u8]>) -> io::Result<()>,
) -> io::Result<()> {
    let mut bytes = [0; MAX_RECORD_BYTES];
    let mut assembly = io::Cursor::new(bytes.as_mut_slice());
    format(&mut assembly)?;
    let length = assembly.position() as usize;
    let record = &bytes[..length];
    // A single write reduces the exposed boundary but is not atomic. A short
    // write leaves incomplete evidence, so stop instead of writing a suffix.
    if output.write(record)? != record.len() {
        return Err(io::Error::new(
            io::ErrorKind::WriteZero,
            "short worker trace write",
        ));
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[derive(Default)]
    struct Sink {
        writes: Vec<Vec<u8>>,
        short: bool,
        error: bool,
        flushed: bool,
    }

    impl Write for Sink {
        fn write(&mut self, bytes: &[u8]) -> io::Result<usize> {
            if self.error {
                return Err(io::ErrorKind::BrokenPipe.into());
            }
            let count = if self.short {
                bytes.len() - 1
            } else {
                bytes.len()
            };
            self.writes.push(bytes[..count].to_vec());
            Ok(count)
        }

        fn flush(&mut self) -> io::Result<()> {
            self.flushed = true;
            Ok(())
        }
    }

    fn completion(reply: Option<ReplyObservation>) -> Message {
        Message::Completion {
            sequence: 1,
            request: 2,
            tick: 3,
            outcome: if reply.is_some() { "reply" } else { "refused" },
            reply,
        }
    }

    fn finish(attempted: u64) -> Message {
        Message::Finish {
            attempted,
            clean_shutdown: true,
        }
    }

    #[test]
    fn worker_trace_writes_each_exact_row_in_one_call() {
        let reply = ReplyObservation {
            request_x_mm: -120,
            request_contact: 1,
            direction: -1,
            steps: 4,
            hits: 2,
            contact_ack: 0,
        };
        let mut sink = Sink::default();
        write_records(&mut sink, 7, 8, [completion(Some(reply)), finish(1)]).unwrap();
        assert_eq!(sink.writes, [
            b"{\"schemaVersion\":1,\"kind\":\"worker_completion\",\"incarnation\":7,\"pid\":8,\"sequence\":1,\"requestId\":\"2\",\"requestTick\":3,\"outcome\":\"reply\",\"direction\":-1,\"steps\":4,\"hits\":2,\"contactAck\":0,\"requestXmm\":-120,\"requestContact\":1}\n".to_vec(),
            b"{\"schemaVersion\":1,\"kind\":\"worker_footer\",\"incarnation\":7,\"pid\":8,\"attemptedRecords\":1,\"writtenRecords\":1,\"droppedRecords\":0,\"complete\":true}\n".to_vec(),
        ]);
        assert!(sink.flushed);
    }

    #[test]
    fn worker_trace_preserves_fault_shape_and_drop_footer() {
        let mut sink = Sink::default();
        write_records(&mut sink, 7, 8, [completion(None), finish(2)]).unwrap();
        assert_eq!(sink.writes, [
            b"{\"schemaVersion\":1,\"kind\":\"worker_completion\",\"incarnation\":7,\"pid\":8,\"sequence\":1,\"requestId\":\"2\",\"requestTick\":3,\"outcome\":\"refused\"}\n".to_vec(),
            b"{\"schemaVersion\":1,\"kind\":\"worker_footer\",\"incarnation\":7,\"pid\":8,\"attemptedRecords\":2,\"writtenRecords\":1,\"droppedRecords\":1,\"complete\":false}\n".to_vec(),
        ]);
    }

    #[test]
    fn worker_trace_bounds_widest_reply_and_refuses_oversized_format() {
        let mut sink = Sink::default();
        write_records(
            &mut sink,
            u64::MAX,
            u32::MAX,
            [Message::Completion {
                sequence: u64::MAX,
                request: u64::MAX,
                tick: u64::MAX,
                outcome: "reply",
                reply: Some(ReplyObservation {
                    request_x_mm: i32::MIN,
                    request_contact: u32::MAX,
                    direction: i32::MIN,
                    steps: u32::MAX,
                    hits: u32::MAX,
                    contact_ack: u32::MAX,
                }),
            }],
        )
        .unwrap();
        assert_eq!(sink.writes.len(), 1);
        assert!(sink.writes[0].len() <= MAX_RECORD_BYTES);
        assert!(sink.writes[0].ends_with(b"}\n"));
        assert_eq!(
            emit_record(&mut sink, |record| record
                .write_all(&[b'x'; MAX_RECORD_BYTES + 1]))
            .unwrap_err()
            .kind(),
            io::ErrorKind::WriteZero
        );
        assert_eq!(sink.writes.len(), 1);
    }

    #[test]
    fn worker_trace_short_write_leaves_no_suffix_or_footer() {
        let mut sink = Sink {
            short: true,
            ..Sink::default()
        };
        let error = write_records(&mut sink, 7, 8, [completion(None), finish(1)]).unwrap_err();
        assert_eq!(error.kind(), io::ErrorKind::WriteZero);
        assert_eq!(sink.writes.len(), 1);
        assert!(!sink.writes[0].ends_with(b"\n"));
        assert!(!sink.flushed);
    }

    #[test]
    fn worker_trace_preserves_write_error_and_skips_footer() {
        let mut sink = Sink {
            error: true,
            ..Sink::default()
        };
        let error = write_records(&mut sink, 7, 8, [completion(None), finish(1)]).unwrap_err();
        assert_eq!(error.kind(), io::ErrorKind::BrokenPipe);
        assert!(sink.writes.is_empty());
        assert!(!sink.flushed);
    }
}
