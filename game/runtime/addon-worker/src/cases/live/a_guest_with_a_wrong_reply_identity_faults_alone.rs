#[test]
fn a_guest_with_a_wrong_reply_identity_faults_alone() {
    // The last request word selects one reply word to change. Zero changes
    // nothing, so that guest echoes its request.
    const GUEST: &str = r#"(module
        (memory (export "memory") 1 1)
        (func (export "wreck_buffer") (result i32) (i32.const 1024))
        (func (export "wreck_exchange") (param i32) (result i32)
            (local $word i32)
            (local.set $word
                (i32.add (i32.const 1024)
                    (i32.mul (i32.load (i32.const 1068)) (i32.const 4))))
            (if (i32.ne (local.get $word) (i32.const 1024)) (then
                (i32.store (local.get $word)
                    (i32.add (i32.load (local.get $word)) (i32.const 1)))))
            (i32.const 48)))"#;
    const HEALTHY: u64 = 1;

    fn request(instance: u64, request: u64, changed: u32) -> (Envelope, Record) {
        let envelope = Envelope {
            incarnation: 4,
            instance,
            owner: 7,
            generation: 3,
            request,
            session: 1,
            tick: 1,
        };
        (envelope, [48, 2, 7, 3, 5, 7, 0, 0, 0, 0, 0, changed])
    }

    let module = wat::parse_str(GUEST).unwrap();
    let digest: [u8; 32] = Sha256::digest(&module).into();
    let build = [0xB2; 32];
    let handshake = Handshake {
        version: VERSION,
        build,
        incarnation: 4,
    };
    let mut sent = vec![Frame::Hello(handshake)];
    let mut expected = vec![Frame::Ready(handshake)];
    // Instances 2, 3 and 4 change the owner, generation and sequence words.
    for instance in HEALTHY..=4 {
        sent.push(Frame::Load(Load {
            instance,
            digest,
            length: module.len() as u32,
            profile: WireProfile::Direct,
            fuel: 100_000,
            epochs: 100,
        }));
        sent.push(Frame::Chunk {
            instance,
            bytes: module.clone(),
        });
        expected.push(Frame::Loaded { instance, digest });
    }
    for changed in 2..=4 {
        let instance = u64::from(changed);
        let (envelope, record) = request(instance, instance, changed);
        sent.push(Frame::Exchange { envelope, record });
        expected.push(Frame::Fault {
            instance,
            request: Some(instance),
            reason: FaultReason::Refused,
        });
        // The healthy guest still answers in the same worker.
        let (envelope, record) = request(HEALTHY, instance, 0);
        sent.push(Frame::Exchange { envelope, record });
        expected.push(Frame::Reply { envelope, record });
    }
    sent.push(Frame::Shutdown);

    let mut input = Vec::new();
    for frame in &sent {
        write_frame(&mut input, frame).unwrap();
    }
    let mut output = Vec::new();
    let result = serve(&mut input.as_slice(), &mut output, build);

    let mut output = output.as_slice();
    let mut received = Vec::new();
    while !output.is_empty() {
        received.push(read_frame(&mut output).unwrap());
    }
    assert!(result.is_ok(), "{result:?} after {received:?}");
    assert_eq!(received, expected);
}
