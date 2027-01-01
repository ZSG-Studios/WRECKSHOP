/// The endpoint's address map is private. A leftover entry shows from outside:
/// it swallows the next datagram from its address instead of opening a link.
#[test]
fn a_closed_link_leaves_no_address_on_the_host() {
    use bevy::prelude::{App, Entity, With};
    use lightyear::prelude::LinkOf;
    use std::net::UdpSocket;
    use std::time::{Duration, Instant};

    fn links(app: &mut App) -> Vec<Entity> {
        app.world_mut()
            .query_filtered::<Entity, With<LinkOf>>()
            .iter(app.world())
            .collect()
    }

    let endpoint = free_endpoint();
    let mut app = host(endpoint, [7; 32]);
    let sockets = [(); 3].map(|()| {
        let socket = UdpSocket::bind("127.0.0.1:0").unwrap();
        socket.connect(endpoint).unwrap();
        socket
    });

    // In the second round each address has had a link that the Host closed.
    for round in 1..=2 {
        // One datagram each, never repeated.
        for socket in &sockets {
            socket.send(b"datagram").unwrap();
        }
        let deadline = Instant::now() + Duration::from_secs(5);
        while links(&mut app).len() < sockets.len() {
            assert!(
                Instant::now() < deadline,
                "round {round}: a datagram opened no link"
            );
            app.update();
            std::thread::sleep(Duration::from_millis(1));
        }
        // `sessions/unjoined.rs` closes a link the same way.
        for link in links(&mut app) {
            app.world_mut().despawn(link);
        }
        app.update();
        assert!(links(&mut app).is_empty());
    }
}
