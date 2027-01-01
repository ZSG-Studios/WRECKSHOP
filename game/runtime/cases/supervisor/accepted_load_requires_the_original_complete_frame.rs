#[test]
fn accepted_load_requires_the_original_complete_frame() {
    let instance = u64::MAX - 1;
    let digest = [0xA9; 32];
    let handshake = Handshake {
        version: live::VERSION,
        build: [0xB2; 32],
        incarnation: 4,
    };
    let mut session = Session::new(handshake);
    session.host(&Frame::Hello(handshake)).unwrap();
    session.worker(&Frame::Ready(handshake)).unwrap();
    session
        .host(&Frame::Load(Load {
            instance,
            digest,
            length: 2,
            profile: live::Profile::Direct,
            fuel: 10,
            epochs: 1,
        }))
        .unwrap();

    let loaded = Frame::Loaded { instance, digest };
    session
        .host(&Frame::Chunk {
            instance,
            bytes: vec![0x31],
        })
        .unwrap();
    assert!(matches!(
        accepted_load(&mut session, loaded.clone()),
        Err(Failure::Transport(io::ErrorKind::InvalidData))
    ));
    session
        .host(&Frame::Chunk {
            instance,
            bytes: vec![0x32],
        })
        .unwrap();
    for bad in [
        Frame::Loaded {
            instance: instance - 1,
            digest,
        },
        Frame::Loaded {
            instance,
            digest: [0xAA; 32],
        },
    ] {
        assert!(matches!(
            accepted_load(&mut session, bad),
            Err(Failure::Transport(io::ErrorKind::InvalidData))
        ));
    }
    let mut wire = Vec::new();
    live::write_frame(&mut wire, &loaded).unwrap();
    let received = live::read_frame(&mut wire.as_slice()).unwrap();
    assert_eq!(accepted_load(&mut session, received).unwrap(), (instance, digest));
    assert!(matches!(
        accepted_load(&mut session, loaded),
        Err(Failure::Transport(io::ErrorKind::InvalidData))
    ));
}
