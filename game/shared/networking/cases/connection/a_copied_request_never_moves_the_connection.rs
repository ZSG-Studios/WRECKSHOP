#[test]
fn a_copied_request_never_moves_the_connection() {
    use bevy::prelude::{App, Entity, Messages, With};
    use lightyear::netcode::NetcodeServerError;
    use lightyear::prelude::server::{ClientOf, NetcodeServer};
    use lightyear::prelude::{Connected, LinkOf, PeerAddr, PeerId, RemoteId};
    use std::net::UdpSocket;
    use std::time::{Duration, Instant};

    /// One update. Returns the links whose packets were refused, and why.
    fn update(app: &mut App) -> Vec<(Entity, String)> {
        app.update();
        std::thread::sleep(Duration::from_millis(1));
        app.world_mut()
            .resource_mut::<Messages<NetcodeServerError>>()
            .drain()
            .map(|refused| (refused.client_entity, refused.error.to_string()))
            .collect()
    }

    /// One update in which no packet is refused.
    fn quiet(app: &mut App) {
        let refused = update(app);
        assert!(refused.is_empty(), "{refused:?}");
    }

    /// The link the Host opened for this socket.
    fn link(app: &mut App, socket: &UdpSocket) -> Entity {
        let address = socket.local_addr().unwrap();
        app.world_mut()
            .query_filtered::<(Entity, &PeerAddr), With<LinkOf>>()
            .iter(app.world())
            .find(|(_, peer)| peer.0 == address)
            .map(|(link, _)| link)
            .expect("the Host has no link for this address")
    }

    /// Whether netcode holds this link as the owner of a connection.
    fn owns(app: &mut App, link: Entity) -> bool {
        let mut servers = app.world_mut().query::<&NetcodeServer>();
        let server = servers.single(app.world()).unwrap();
        server.connection_timing(link).is_some()
    }

    let endpoint = free_endpoint();
    let root = std::env::temp_dir().join(format!("wreckshop-copied-{}", std::process::id()));
    std::fs::create_dir_all(root.join(".data/tmp")).unwrap();
    let mut credentials = ServerCredentials::provision(&root, "copied", endpoint, false).unwrap();
    let mut app = host(endpoint, credentials.private_key());
    let ticket = root.join(".data/tmp/connect-copied/player.token");
    let attempt = credentials.issue(1, &ticket).unwrap();
    let token = connect_token(&ticket);
    // Nothing below reads a file, so a failure leaves no key behind.
    credentials.cleanup().unwrap();
    std::fs::remove_dir_all(&root).unwrap();

    let sockets = [(); 2].map(|()| {
        let socket = UdpSocket::bind("127.0.0.1:0").unwrap();
        socket.connect(endpoint).unwrap();
        socket.set_nonblocking(true).unwrap();
        socket
    });
    let deadline = Instant::now() + Duration::from_secs(5);

    // The client asks first. Then someone who saw its request sends the same bytes
    // from another address. The Host answers both, so the copy is the newest request.
    let [answer, _] = [&sockets[0], &sockets[1]].map(|socket| {
        socket.send(&request(&token)).unwrap();
        let mut reply = [0; 2048];
        let length = loop {
            quiet(&mut app);
            if let Ok(length) = socket.recv(&mut reply) {
                break length;
            }
            assert!(Instant::now() < deadline, "the server sent no challenge");
        };
        assert_eq!(reply[0] & 0xF, 2, "the reply is not a challenge");
        response(&token, &reply[..length])
    });
    let [client, copy] = &sockets;
    let (own, copied) = (link(&mut app, client), link(&mut app, copy));
    assert_ne!(own, copied);

    // The client's own answer, copied and sent first, takes nothing.
    copy.send(&answer).unwrap();
    let refused = loop {
        let refused = update(&mut app);
        assert!(!owns(&mut app, copied), "the copied answer took the connection");
        if !refused.is_empty() {
            break refused;
        }
        assert!(Instant::now() < deadline, "the copied answer was not refused");
    };
    assert_eq!(refused.len(), 1, "{refused:?}");
    assert_eq!(refused[0].0, copied);
    assert!(
        refused[0].1.ends_with("server ignored non-connection-request packet"),
        "{refused:?}"
    );

    client.send(&answer).unwrap();
    let mut joined = app
        .world_mut()
        .query_filtered::<(Entity, &RemoteId), (With<Connected>, With<ClientOf>)>();
    let connected = loop {
        quiet(&mut app);
        let connected: Vec<_> = joined
            .iter(app.world())
            .map(|(link, remote)| (link, remote.0))
            .collect();
        if !connected.is_empty() {
            break connected;
        }
        assert!(Instant::now() < deadline, "the client did not join");
    };

    // The client's own link holds the connection, in the game and in netcode.
    assert_eq!(connected, [(own, PeerId::Netcode(attempt))]);
    assert!(owns(&mut app, own), "the connection left the client's link");
    assert!(!owns(&mut app, copied), "the copied request took the connection");

    // A packet from the copy's address is refused, even one the client's keys sealed.
    let leave = leave(&token);
    copy.send(&leave).unwrap();
    let refused = loop {
        let refused = update(&mut app);
        assert!(owns(&mut app, own), "the copy's address ended the connection");
        if !refused.is_empty() {
            break refused;
        }
        assert!(Instant::now() < deadline, "the copy's packet was not refused");
    };
    assert_eq!(refused.len(), 1, "{refused:?}");
    assert_eq!(refused[0].0, copied);
    assert!(
        refused[0].1.ends_with("server ignored non-connection-request packet"),
        "{refused:?}"
    );

    // The same packet from the client's own address does end it.
    client.send(&leave).unwrap();
    while app.world().get_entity(own).is_ok() {
        quiet(&mut app);
        assert!(Instant::now() < deadline, "the client's own leave was ignored");
    }
}
