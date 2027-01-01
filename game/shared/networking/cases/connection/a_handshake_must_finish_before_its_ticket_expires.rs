/// The answer a client gives to `challenge`. It opens the body with the ticket's
/// second key and seals the same body with the first.
fn response(token: &[u8], challenge: &[u8]) -> Vec<u8> {
    use chacha20poly1305::{AeadInPlace, ChaCha20Poly1305, KeyInit};

    // Both keys follow the ticket's timeout and its one IPv4 address.
    let cipher = |key: &[u8]| ChaCha20Poly1305::new_from_slice(key).unwrap();
    let (to_server, to_client) = (cipher(&token[1100..1132]), cipher(&token[1132..1164]));
    // Every packet is bound to the netcode version, the protocol and its first byte.
    let bound = |prefix: u8| [&token[..21], &[prefix][..]].concat();

    // The packet number is little-endian in the packet and big-endian in the nonce.
    let digits = usize::from(challenge[0] >> 4);
    let mut nonce = [0; 12];
    for (place, digit) in nonce.iter_mut().rev().zip(&challenge[1..=digits]) {
        *place = *digit;
    }
    let (body, mac) = challenge[1 + digits..].split_at(challenge.len() - 1 - digits - 16);
    let mut body = body.to_vec();
    to_client
        .decrypt_in_place_detached(
            &nonce.into(),
            &bound(challenge[0]),
            &mut body,
            mac.into(),
        )
        .unwrap();

    // Kind 3 is the response. Its one-byte packet number is zero.
    let prefix = 0x13;
    let mac = to_server
        .encrypt_in_place_detached(&[0; 12].into(), &bound(prefix), &mut body)
        .unwrap();
    [&[prefix, 0][..], &body[..], &mac[..]].concat()
}

#[test]
fn a_handshake_must_finish_before_its_ticket_expires() {
    use bevy::prelude::{App, Messages, With};
    use lightyear::netcode::NetcodeServerError;
    use lightyear::prelude::server::ClientOf;
    use lightyear::prelude::{Connected, PeerId, RemoteId};
    use std::net::UdpSocket;
    use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};

    fn errors(app: &mut App) -> Vec<String> {
        app.world_mut()
            .resource_mut::<Messages<NetcodeServerError>>()
            .drain()
            .map(|refused| refused.error.to_string())
            .collect()
    }
    // Netcode compares whole Unix seconds.
    let now = || SystemTime::now().duration_since(UNIX_EPOCH).unwrap().as_secs();

    let endpoint = free_endpoint();
    let root = std::env::temp_dir().join(format!("wreckshop-handshake-{}", std::process::id()));
    std::fs::create_dir_all(root.join(".data/tmp")).unwrap();
    let mut credentials =
        ServerCredentials::provision(&root, "handshake", endpoint, false).unwrap();
    let mut app = host(endpoint, credentials.private_key());
    // The server already runs, so its startup uses none of the short lifetime.
    let directory = root.join(".data/tmp/connect-handshake");
    let (short, ordinary) = (directory.join("short.token"), directory.join("ordinary.token"));
    credentials.issue_for(1, &short, 5).unwrap();
    let admitted = credentials.issue(2, &ordinary).unwrap();
    let tokens = [connect_token(&short), connect_token(&ordinary)];
    // Nothing below reads a file, so a failure leaves no key behind.
    credentials.cleanup().unwrap();
    std::fs::remove_dir_all(&root).unwrap();

    let sockets = [(); 2].map(|()| {
        let socket = UdpSocket::bind("127.0.0.1:0").unwrap();
        socket.connect(endpoint).unwrap();
        socket.set_nonblocking(true).unwrap();
        socket
    });
    // Both players ask twice, as a client does until it is answered.
    let mut responses = [Vec::new(), Vec::new()];
    for _ in 0..2 {
        for ((socket, token), answer) in sockets.iter().zip(&tokens).zip(&mut responses) {
            socket.send(&request(token)).unwrap();
            let deadline = Instant::now() + Duration::from_secs(5);
            let mut reply = [0; 2048];
            let length = loop {
                app.update();
                assert_eq!(errors(&mut app), Vec::<String>::new());
                if let Ok(length) = socket.recv(&mut reply) {
                    break length;
                }
                assert!(Instant::now() < deadline, "the server sent no challenge");
                std::thread::sleep(Duration::from_millis(1));
            };
            assert_eq!(reply[0] & 0xF, 2, "the reply is not a challenge");
            *answer = response(token, &reply[..length]);
        }
    }

    // Both players answer at the same moment. Only the first ticket has expired.
    let expiry = u64::from_be_bytes(tokens[0][29..37].try_into().unwrap());
    while now() < expiry {
        app.update();
        std::thread::sleep(Duration::from_millis(1));
    }
    assert_eq!(errors(&mut app), Vec::<String>::new());
    for (socket, answer) in sockets.iter().zip(&responses) {
        socket.send(answer).unwrap();
    }
    let deadline = Instant::now() + Duration::from_secs(5);
    let (mut refused, mut connected) = (Vec::new(), Vec::new());
    while (refused.is_empty() || connected.is_empty()) && Instant::now() < deadline {
        app.update();
        refused.extend(errors(&mut app));
        connected = app
            .world_mut()
            .query_filtered::<&RemoteId, (With<Connected>, With<ClientOf>)>()
            .iter(app.world())
            .map(|remote| remote.0)
            .collect();
        std::thread::sleep(Duration::from_millis(1));
    }

    assert_eq!(connected, [PeerId::Netcode(admitted)]);
    assert_eq!(refused.len(), 1, "{refused:?}");
    // The expired entry is gone, so its link is unknown again.
    assert!(
        refused[0].ends_with("server ignored non-connection-request packet"),
        "{refused:?}"
    );
}
