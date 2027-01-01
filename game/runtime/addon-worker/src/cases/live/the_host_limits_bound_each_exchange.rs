#[test]
fn the_host_limits_bound_each_exchange() {
    // Every exchange spends about 600,000 fuel and then echoes its request.
    const BUSY: &str = r#"(module
        (memory (export "memory") 1 1)
        (func (export "wreck_buffer") (result i32) (i32.const 1024))
        (func (export "wreck_exchange") (param i32) (result i32)
            (local $n i32)
            (local.set $n (i32.const 100000))
            (loop $again
                (local.set $n (i32.sub (local.get $n) (i32.const 1)))
                (br_if $again (local.get $n)))
            (i32.const 48)))"#;
    // The first exchange is cheap. Every later one spends about 600,000 fuel.
    const LATER_BUSY: &str = r#"(module
        (memory (export "memory") 1 1)
        (func (export "wreck_buffer") (result i32) (i32.const 1024))
        (func (export "wreck_exchange") (param i32) (result i32)
            (local $n i32)
            (if (i32.load (i32.const 2048)) (then
                (local.set $n (i32.const 100000))
                (loop $again
                    (local.set $n (i32.sub (local.get $n) (i32.const 1)))
                    (br_if $again (local.get $n)))))
            (i32.store (i32.const 2048) (i32.const 1))
            (i32.const 48)))"#;
    // Each turn asks for the memory size through the runtime, so elapsed time
    // passes long before the first exchange runs out of fuel.
    const LOOPING: &str = r#"(module
        (memory (export "memory") 1 1)
        (func (export "wreck_buffer") (result i32) (i32.const 1024))
        (func (export "wreck_exchange") (param i32) (result i32)
            (loop $again
                (drop (memory.grow (i32.const 0)))
                (br $again))
            (i32.const 48)))"#;

    fn exchange(request: u64) -> (Envelope, Record) {
        let envelope = Envelope {
            incarnation: 4,
            instance: 1,
            owner: 7,
            generation: 3,
            request,
            session: 1,
            tick: request,
        };
        (envelope, [48, 2, 7, 3, request as u32, 7, 0, 0, 0, 0, 0, 0])
    }

    /// Loads one guest and returns the worker's answers to its exchanges.
    fn answers(guest: &str, fuel: u64, epochs: u64, exchanges: u64) -> Vec<Frame> {
        let module = wat::parse_str(guest).unwrap();
        let build = [0xB2; 32];
        let mut sent = vec![
            Frame::Hello(Handshake {
                version: VERSION,
                build,
                incarnation: 4,
            }),
            Frame::Load(Load {
                instance: 1,
                digest: Sha256::digest(&module).into(),
                length: module.len() as u32,
                profile: WireProfile::Direct,
                fuel,
                epochs,
            }),
            Frame::Chunk {
                instance: 1,
                bytes: module,
            },
        ];
        for request in 1..=exchanges {
            let (envelope, record) = exchange(request);
            sent.push(Frame::Exchange { envelope, record });
        }
        sent.push(Frame::Shutdown);

        let mut input = Vec::new();
        for frame in &sent {
            write_frame(&mut input, frame).unwrap();
        }
        let mut output = Vec::new();
        let result = serve(&mut input.as_slice(), &mut output, build);
        assert!(result.is_ok(), "{result:?}");
        let mut output = output.as_slice();
        let mut received = Vec::new();
        while !output.is_empty() {
            received.push(read_frame(&mut output).unwrap());
        }
        // Ready and Loaded come first.
        received.split_off(2)
    }

    fn reply(request: u64) -> Frame {
        let (envelope, record) = exchange(request);
        Frame::Reply { envelope, record }
    }

    fn fault(request: u64, reason: FaultReason) -> Frame {
        Frame::Fault {
            instance: 1,
            request: Some(request),
            reason,
        }
    }

    // The worker's own limit would stop the second exchange at 100,000 fuel.
    assert_eq!(answers(BUSY, 1_000_000, 20, 2), [reply(1), reply(2)]);
    // The Host's fuel ends even the first exchange.
    assert_eq!(answers(BUSY, 10_000, 20, 1), [fault(1, FaultReason::Fuel)]);
    // It also ends a later exchange.
    assert_eq!(
        answers(LATER_BUSY, 10_000, 20, 2),
        [reply(1), fault(2, FaultReason::Fuel)]
    );
    // The Host's deadline of 2 epochs ends even the first exchange. The bound
    // below separates it from the worker's own 100 epochs, which cannot end
    // before about 990 ms.
    let started = std::time::Instant::now();
    assert_eq!(
        answers(LOOPING, 100_000_000, 2, 1),
        [fault(1, FaultReason::Deadline)]
    );
    let elapsed = started.elapsed();
    assert!(elapsed < std::time::Duration::from_millis(900), "{elapsed:?}");
}
