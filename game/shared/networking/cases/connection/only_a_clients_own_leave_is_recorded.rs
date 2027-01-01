/// The packet a client sends to leave: kind 6, an empty body and packet number 1.
fn leave(token: &[u8]) -> Vec<u8> {
    use chacha20poly1305::{AeadInPlace, ChaCha20Poly1305, KeyInit};

    let prefix = 0x16;
    let mut nonce = [0; 12];
    nonce[11] = 1;
    let mac = ChaCha20Poly1305::new_from_slice(&token[1100..1132])
        .unwrap()
        .encrypt_in_place_detached(
            &nonce.into(),
            &[&token[..21], &[prefix][..]].concat(),
            &mut [],
        )
        .unwrap();
    [&[prefix, 1][..], &mac[..]].concat()
}

#[test]
fn only_a_clients_own_leave_is_recorded() {
    use bevy::prelude::{App, Entity, With};
    use bevy::time::TimeUpdateStrategy;
    use lightyear::prelude::server::{ClientOf, NetcodeServer, Stop};
    use lightyear::prelude::{Connected, Disconnect, PeerId, RemoteId};
    use std::net::UdpSocket;
    use std::time::{Duration, Instant};

    struct Player {
        attempt: u64,
        token: Vec<u8>,
        socket: UdpSocket,
        link: Entity,
    }

    /// Advances the Host's clock by `each` in every later update.
    fn pace(app: &mut App, each: Duration) {
        app.insert_resource(TimeUpdateStrategy::ManualDuration(each));
    }

    /// One update. Returns the leaves and the number of timeouts it recorded.
    fn update(app: &mut App) -> (Vec<(Entity, u64)>, usize) {
        app.update();
        std::thread::sleep(Duration::from_millis(1));
        let mut servers = app.world_mut().query::<&NetcodeServer>();
        let server = servers.single(app.world()).unwrap();
        let Some(batch) = server.timeout_observations() else {
            return (Vec::new(), 0);
        };
        assert_eq!(batch.dropped, 0);
        let leaves = batch.leaves.iter();
        (
            leaves.map(|leave| (leave.entity, leave.client_id)).collect(),
            batch.events.len(),
        )
    }

    /// One update of the Host, in which nobody leaves and nobody times out.
    fn quiet(app: &mut App) {
        assert_eq!(update(app), (Vec::new(), 0));
    }

    fn open(app: &App, player: &Player) -> bool {
        app.world().get_entity(player.link).is_ok()
    }

    /// Joins with the ticket, as a client does.
    fn join(app: &mut App, endpoint: SocketAddr, (attempt, token): (u64, Vec<u8>)) -> Player {
        let socket = UdpSocket::bind("127.0.0.1:0").unwrap();
        socket.connect(endpoint).unwrap();
        socket.set_nonblocking(true).unwrap();
        socket.send(&request(&token)).unwrap();
        let deadline = Instant::now() + Duration::from_secs(5);
        let mut reply = [0; 2048];
        let length = loop {
            quiet(app);
            if let Ok(length) = socket.recv(&mut reply) {
                break length;
            }
            assert!(Instant::now() < deadline, "the server sent no challenge");
        };
        socket.send(&response(&token, &reply[..length])).unwrap();
        let mut joined = app
            .world_mut()
            .query_filtered::<(Entity, &RemoteId), (With<Connected>, With<ClientOf>)>();
        loop {
            quiet(app);
            let link = joined
                .iter(app.world())
                .find(|(_, remote)| remote.0 == PeerId::Netcode(attempt))
                .map(|(link, _)| link);
            if let Some(link) = link {
                return Player { attempt, token, socket, link };
            }
            assert!(Instant::now() < deadline, "the player did not join");
        }
    }

    let endpoint = free_endpoint();
    let root = std::env::temp_dir().join(format!("wreckshop-leave-{}", std::process::id()));
    std::fs::create_dir_all(root.join(".data/tmp")).unwrap();
    let mut credentials = ServerCredentials::provision(&root, "leave", endpoint, false).unwrap();
    let mut app = host(endpoint, credentials.private_key());
    let directory = root.join(".data/tmp/connect-leave");
    let tickets = [1, 2, 3, 4].map(|player| {
        let ticket = directory.join(format!("{player}.token"));
        let attempt = credentials.issue(player, &ticket).unwrap();
        (attempt, connect_token(&ticket))
    });
    // Nothing below reads a file, so a failure leaves no key behind.
    credentials.cleanup().unwrap();
    std::fs::remove_dir_all(&root).unwrap();

    // The case drives the Host's clock, so nobody times out before the step for it.
    pace(&mut app, Duration::from_millis(1));
    let [leaver, dropped, silent, last] = tickets;
    let leaver = join(&mut app, endpoint, leaver);
    let dropped = join(&mut app, endpoint, dropped);
    let silent = join(&mut app, endpoint, silent);
    let deadline = Instant::now() + Duration::from_secs(10);

    // A client repeats its packet. One leave is recorded, in the update that ends the link.
    for _ in 0..2 {
        leaver.socket.send(&leave(&leaver.token)).unwrap();
    }
    loop {
        assert!(Instant::now() < deadline, "the leaver's link stayed open");
        let observed = update(&mut app);
        if !open(&app, &leaver) {
            assert_eq!(observed, (vec![(leaver.link, leaver.attempt)], 0));
            break;
        }
        assert_eq!(observed, (Vec::new(), 0));
    }
    for _ in 0..20 {
        quiet(&mut app);
    }

    // The Host ends one connection, as for a replaced player.
    app.world_mut().trigger(Disconnect { entity: dropped.link });
    while open(&app, &dropped) {
        assert!(Instant::now() < deadline, "the dropped link stayed open");
        quiet(&mut app);
    }

    // The silent player times out.
    assert!(open(&app, &silent));
    let too_long = CONNECTION_TIMEOUT_SECONDS as u64 + 1;
    pace(&mut app, Duration::from_secs(too_long));
    assert_eq!(update(&mut app), (Vec::new(), 1));
    assert!(!open(&app, &silent));
    pace(&mut app, Duration::from_millis(1));

    // The Host stops while a player is connected.
    let last = join(&mut app, endpoint, last);
    let entity = app
        .world_mut()
        .query_filtered::<Entity, With<NetcodeServer>>()
        .single(app.world())
        .unwrap();
    app.world_mut().trigger(Stop { entity });
    while open(&app, &last) {
        assert!(Instant::now() < deadline, "the last link stayed open");
        quiet(&mut app);
    }
}
