//! Literal little-endian examples, independent of the writer and its lengths.
use super::*;
use std::io::Read;

const HELLO: Handshake = Handshake {
    version: 1,
    build: [0xab; 32],
    incarnation: 0x0807060504030201,
};
const LOAD: Load = Load {
    instance: 2,
    digest: [0xcd; 32],
    length: 3,
    profile: Profile::Direct,
    fuel: 256,
    epochs: 5,
};
const ENV: Envelope = Envelope {
    incarnation: HELLO.incarnation,
    instance: 2,
    owner: 3,
    generation: 4,
    request: 5,
    session: 6,
    tick: 7,
};
const REQUEST: Record = [48, 2, 3, 4, 9, 7, 100, u32::MAX, 1, 4, 0, 0];
const REPLY: Record = [48, 2, 3, 4, 9, 7, u32::MAX, 100, 5, 1, 1, 0];

fn hex(text: &str) -> Vec<u8> {
    text.split_whitespace()
        .flat_map(|group| {
            assert_eq!(group.len() % 2, 0);
            (0..group.len())
                .step_by(2)
                .map(move |i| u8::from_str_radix(&group[i..i + 2], 16).unwrap())
        })
        .collect()
}

fn vectors() -> Vec<(Frame, Vec<u8>)> {
    let identity = "01000000 abababababababababababababababababababababababababababababababab 0102030405060708";
    let module =
        "0200000000000000 cdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcd";
    let envelope = "0102030405060708 0200000000000000 03000000 04000000 0500000000000000 0600000000000000 0700000000000000";
    vec![
        (Frame::Hello(HELLO), hex(&format!("2d000000 01 {identity}"))),
        (Frame::Ready(HELLO), hex(&format!("2d000000 02 {identity}"))),
        (
            Frame::Load(LOAD),
            hex(&format!(
                "3e000000 03 {module} 03000000 01 0001000000000000 0500000000000000"
            )),
        ),
        (
            Frame::Chunk {
                instance: 2,
                bytes: vec![1, 2, 3],
            },
            hex("0c000000 04 0200000000000000 010203"),
        ),
        (
            Frame::Loaded {
                instance: 2,
                digest: LOAD.digest,
            },
            hex(&format!("29000000 05 {module}")),
        ),
        (
            Frame::Exchange {
                envelope: ENV,
                record: REQUEST,
            },
            hex(&format!(
                "61000000 06 {envelope} 30000000 02000000 03000000 04000000 09000000 07000000 64000000 ffffffff 01000000 04000000 00000000 00000000"
            )),
        ),
        (
            Frame::Reply {
                envelope: ENV,
                record: REPLY,
            },
            hex(&format!(
                "61000000 07 {envelope} 30000000 02000000 03000000 04000000 09000000 07000000 ffffffff 64000000 05000000 01000000 01000000 00000000"
            )),
        ),
        (
            Frame::Fault {
                instance: 2,
                request: Some(5),
                reason: FaultReason::Trap,
            },
            hex("13000000 08 0200000000000000 01 0500000000000000 02"),
        ),
        (
            Frame::Fault {
                instance: 2,
                request: None,
                reason: FaultReason::Module,
            },
            hex("13000000 08 0200000000000000 00 0000000000000000 01"),
        ),
        (
            Frame::Unload { instance: 2 },
            hex("09000000 09 0200000000000000"),
        ),
        (Frame::Shutdown, hex("01000000 0a")),
    ]
}

fn check_wire_vectors() {
    for (frame, expected) in vectors() {
        let mut bytes = Vec::new();
        write_frame(&mut bytes, &frame).unwrap();
        assert_eq!(bytes, expected);
        let mut input = expected.as_slice();
        assert_eq!(read_frame(&mut input).unwrap(), frame);
        assert!(input.is_empty());
    }
}

include!(concat!(
    "cases/tests/",
    env!("CARGO_PKG_NAME"),
    "/wire_vectors.rs"
));

fn check_joined_read(bytes: &[u8], cut: usize, frame: &Frame) {
    let mut input = bytes[..cut].chain(&bytes[cut..]);
    assert_eq!(&read_frame(&mut input).unwrap(), frame);
    assert_eq!(read_frame(&mut input).unwrap(), Frame::Shutdown);
}

fn check_split_and_join() {
    for (frame, mut bytes) in vectors() {
        let end = bytes.len();
        bytes.extend([1, 0, 0, 0, 10]);
        for cut in 0..=bytes.len() {
            check_joined_read(&bytes, cut, &frame);
            if cut < end {
                assert_eq!(
                    read_frame(&mut &bytes[..cut]).unwrap_err().kind(),
                    io::ErrorKind::UnexpectedEof
                );
            }
        }
    }
}

include!(concat!(
    "cases/tests/",
    env!("CARGO_PKG_NAME"),
    "/split_and_join.rs"
));

fn reject_invalid_encodings() {
    for text in [
        "00000000",
        "01000100",
        "01000000 ff",
        "02000000 0a 00",
        "09000000 04",
        "60000000 07",
    ] {
        assert_eq!(
            read_frame(&mut hex(text).as_slice()).unwrap_err().kind(),
            io::ErrorKind::InvalidData
        );
    }
}

fn check_invalid_frames() {
    reject_invalid_encodings();
    let mut bytes = Vec::new();
    let mut chunk = Frame::Chunk {
        instance: 2,
        bytes: vec![0; 65527],
    };
    write_frame(&mut bytes, &chunk).unwrap();
    assert_eq!(bytes.len(), 65540);
    assert_eq!(read_frame(&mut bytes.as_slice()).unwrap(), chunk);
    if let Frame::Chunk { bytes, .. } = &mut chunk {
        bytes.push(1);
    }
    assert!(write_frame(&mut bytes, &chunk).is_err());
    for length in [0, 67108865] {
        assert!(write_frame(&mut Vec::new(), &Frame::Load(Load { length, ..LOAD })).is_err());
    }
}

include!(concat!(
    "cases/tests/",
    env!("CARGO_PKG_NAME"),
    "/invalid_frames.rs"
));

fn loading() -> Session {
    let mut session = Session::new(HELLO);
    session.host(&Frame::Hello(HELLO)).unwrap();
    session.worker(&Frame::Ready(HELLO)).unwrap();
    session.host(&Frame::Load(LOAD)).unwrap();
    session
        .host(&Frame::Chunk {
            instance: 2,
            bytes: vec![1],
        })
        .unwrap();
    session
}

fn ready() -> Session {
    let mut session = loading();
    session
        .host(&Frame::Chunk {
            instance: 2,
            bytes: vec![2, 3],
        })
        .unwrap();
    session
        .worker(&Frame::Loaded {
            instance: 2,
            digest: LOAD.digest,
        })
        .unwrap();
    session
}

const SEND: Frame = Frame::Exchange {
    envelope: ENV,
    record: REQUEST,
};
const RECEIVE: Frame = Frame::Reply {
    envelope: ENV,
    record: REPLY,
};

fn reject_invalid_load_sequence() {
    assert!(
        loading()
            .worker(&Frame::Loaded {
                instance: 2,
                digest: LOAD.digest
            })
            .is_err()
    );
    assert!(
        loading()
            .host(&Frame::Chunk {
                instance: 2,
                bytes: vec![1, 2, 3]
            })
            .is_err()
    );
    let mut bad = loading();
    bad.host(&Frame::Chunk {
        instance: 2,
        bytes: vec![2, 3],
    })
    .unwrap();
    assert!(
        bad.worker(&Frame::Loaded {
            instance: 2,
            digest: [0; 32]
        })
        .is_err()
    );
}

fn reject_incorrect_handshake() {
    assert!(
        Session::new(HELLO)
            .host(&Frame::Hello(Handshake {
                build: [0; 32],
                ..HELLO
            }))
            .is_err()
    );
}

fn check_session_order() {
    assert!(Session::new(HELLO).host(&SEND).is_err());
    reject_incorrect_handshake();
    reject_invalid_load_sequence();
    let mut session = ready();
    session.host(&SEND).unwrap();
    session.worker(&RECEIVE).unwrap();
    session.host(&Frame::Unload { instance: 2 }).unwrap();
    session.host(&Frame::Shutdown).unwrap();
    assert!(session.host(&Frame::Hello(HELLO)).is_err());
}

include!(concat!(
    "cases/tests/",
    env!("CARGO_PKG_NAME"),
    "/session_order.rs"
));

fn pending() -> Session {
    let mut s = ready();
    s.host(&SEND).unwrap();
    s
}

fn reject_mismatched_replies() {
    for envelope in [
        Envelope {
            incarnation: 0,
            ..ENV
        },
        Envelope { instance: 3, ..ENV },
        Envelope { owner: 4, ..ENV },
        Envelope {
            generation: 5,
            ..ENV
        },
        Envelope { request: 6, ..ENV },
        Envelope { session: 7, ..ENV },
        Envelope { tick: 8, ..ENV },
    ] {
        assert!(
            pending()
                .worker(&Frame::Reply {
                    envelope,
                    record: REPLY
                })
                .is_err()
        );
    }
    for i in 2..=4 {
        let mut record = REPLY;
        record[i] += 1;
        assert!(
            pending()
                .worker(&Frame::Reply {
                    envelope: ENV,
                    record
                })
                .is_err()
        );
    }
}

fn send_after_expiry(session: &mut Session) -> Frame {
    let next = Envelope {
        request: 6,
        tick: 8,
        ..ENV
    };
    let mut request = REQUEST;
    request[4] = 10;
    session
        .host(&Frame::Exchange {
            envelope: next,
            record: request,
        })
        .unwrap();
    let mut reply = REPLY;
    reply[4] = 10;
    Frame::Reply {
        envelope: next,
        record: reply,
    }
}

fn faulted() -> Session {
    let mut failed = pending();
    failed
        .worker(&Frame::Fault {
            instance: 2,
            request: Some(5),
            reason: FaultReason::Trap,
        })
        .unwrap();
    failed
}

fn check_correlation_and_expiry() {
    assert!(pending().host(&SEND).is_err());
    reject_mismatched_replies();
    let mut session = pending();
    assert!(!session.expire(2, 6));
    assert!(session.expire(2, 5));
    let current = send_after_expiry(&mut session);
    session.worker(&current).unwrap();
    assert!(session.worker(&current).is_err());
    let mut late = pending();
    assert!(late.expire(2, 5));
    assert!(late.worker(&RECEIVE).is_err());
    let mut failed = faulted();
    assert!(failed.host(&SEND).is_err());
}

include!(concat!(
    "cases/tests/",
    env!("CARGO_PKG_NAME"),
    "/correlation_and_expiry.rs"
));

// Two ticks on the same loaded instance. The second request carries forward
// the first step and hit, but no new contact. Module bytes and build identity
// are opaque transport fixtures. These tests do not instantiate a guest.
const NEXT: Envelope = Envelope {
    request: 6,
    tick: 8,
    ..ENV
};
const NEXT_SEND: Frame = Frame::Exchange {
    envelope: NEXT,
    record: [48, 2, 3, 4, 10, 7, 90, 1, 0, 5, 1, 0],
};
const NEXT_REPLY: Frame = Frame::Reply {
    envelope: NEXT,
    record: [48, 2, 3, 4, 10, 7, 1, 90, 6, 1, 0, 0],
};

// Handwritten bytes for each pipe, in its own delivery order. In particular,
// the reply swaps the two signed input words and moves the counters forward.
fn movement_pipes() -> (Vec<u8>, Vec<u8>) {
    let to_worker = hex("
        2d000000 01 01000000 abababababababababababababababababababababababababababababababab 0102030405060708
        3e000000 03 0200000000000000 cdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcd
                    03000000 01 0001000000000000 0500000000000000
        0a000000 04 0200000000000000 01
        0b000000 04 0200000000000000 0203
        61000000 06 0102030405060708 0200000000000000 03000000 04000000
                    0500000000000000 0600000000000000 0700000000000000
                    30000000 02000000 03000000 04000000 09000000 07000000
                    64000000 ffffffff 01000000 04000000 00000000 00000000
        61000000 06 0102030405060708 0200000000000000 03000000 04000000
                    0600000000000000 0600000000000000 0800000000000000
                    30000000 02000000 03000000 04000000 0a000000 07000000
                    5a000000 01000000 00000000 05000000 01000000 00000000
        01000000 0a");
    let to_host = hex("
        2d000000 02 01000000 abababababababababababababababababababababababababababababababab 0102030405060708
        29000000 05 0200000000000000 cdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcd
        61000000 07 0102030405060708 0200000000000000 03000000 04000000
                    0500000000000000 0600000000000000 0700000000000000
                    30000000 02000000 03000000 04000000 09000000 07000000
                    ffffffff 64000000 05000000 01000000 01000000 00000000
        61000000 07 0102030405060708 0200000000000000 03000000 04000000
                    0600000000000000 0600000000000000 0800000000000000
                    30000000 02000000 03000000 04000000 0a000000 07000000
                    01000000 5a000000 06000000 01000000 00000000 00000000");
    (to_worker, to_host)
}

fn host_frames() -> [Frame; 7] {
    [
        Frame::Hello(HELLO),
        Frame::Load(LOAD),
        Frame::Chunk {
            instance: 2,
            bytes: vec![1],
        },
        Frame::Chunk {
            instance: 2,
            bytes: vec![2, 3],
        },
        SEND,
        NEXT_SEND,
        Frame::Shutdown,
    ]
}

fn worker_frames() -> [Frame; 4] {
    [
        Frame::Ready(HELLO),
        Frame::Loaded {
            instance: 2,
            digest: LOAD.digest,
        },
        RECEIVE,
        NEXT_REPLY,
    ]
}

fn exchange_movement_frames(mut requests: &[u8], mut replies: &[u8]) -> (Vec<u8>, Vec<u8>) {
    let mut host = Session::new(HELLO);
    let mut worker = Session::new(HELLO);
    let mut sent = Vec::new();
    let mut returned = Vec::new();
    let mut responses = worker_frames().into_iter();
    for frame in host_frames() {
        host.host(&frame).unwrap();
        write_frame(&mut sent, &frame).unwrap();
        let received = read_frame(&mut requests).unwrap();
        assert_eq!(received, frame);
        worker.host(&received).unwrap();
        // No acknowledgement for the load header, partial chunk or shutdown.
        if matches!(frame, Frame::Load(_) | Frame::Shutdown)
            || matches!(&frame, Frame::Chunk { bytes, .. } if bytes.len() == 1)
        {
            continue;
        }
        let response = responses.next().unwrap();
        worker.worker(&response).unwrap();
        write_frame(&mut returned, &response).unwrap();
        let received = read_frame(&mut replies).unwrap();
        assert_eq!(received, response);
        host.worker(&received).unwrap();
    }
    assert!(responses.next().is_none());
    assert!(requests.is_empty() && replies.is_empty());
    (sent, returned)
}

include!(concat!(
    "cases/tests/",
    env!("CARGO_PKG_NAME"),
    "/movement_session_vectors.rs"
));

fn check_stream_split(bytes: &[u8], frames: &[Frame], cut: usize) {
    let (first, second) = bytes.split_at(cut);
    let mut stream = first.chain(second);
    for expected in frames {
        assert_eq!(&read_frame(&mut stream).unwrap(), expected, "split at {cut}");
    }
    let (left, right) = stream.into_inner();
    assert!(left.is_empty() && right.is_empty(), "split at {cut}");
}

fn check_movement_session_stream_boundaries() {
    let (to_worker, to_host) = movement_pipes();
    for cut in 0..=to_worker.len() {
        check_stream_split(&to_worker, &host_frames(), cut);
    }
    for cut in 0..=to_host.len() {
        check_stream_split(&to_host, &worker_frames(), cut);
    }
}

include!(concat!(
    "cases/tests/",
    env!("CARGO_PKG_NAME"),
    "/movement_session_stream_boundaries.rs"
));
