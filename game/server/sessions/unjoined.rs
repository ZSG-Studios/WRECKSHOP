//! Bounds the links that have opened but not joined. Any datagram opens one.
use bevy::prelude::*;
use lightyear::{
    connection::client::Disconnecting,
    prelude::{Connected, Connecting, LinkOf},
};
use std::time::Duration;

/// The longest life of a ticket, so no honest handshake lasts longer.
const JOIN_TIME: Duration =
    Duration::from_secs(crate::shared::networking::connection::TOKEN_SECONDS.unsigned_abs() as u64);
/// Twice the player limit, so a full Host can be replaced by a second full group.
const LINKS: usize = 128;

/// When this Host first saw the link, on the real clock.
#[derive(Component)]
pub(super) struct Opened(Duration);

/// Close each link that has not joined in time, then the excess. A link with an
/// accepted ticket is kept before one without, and an older link before a newer one.
/// The time counts from the opening, so a link that joined and then lost its
/// connection gets no second wait.
/// Runs in `Last`, after the replies of this frame are sent.
pub(super) fn close(
    mut commands: Commands,
    time: Res<Time<Real>>,
    links: Query<
        (Entity, Option<&Opened>, Has<Connecting>),
        (With<LinkOf>, Without<Connected>, Without<Disconnecting>),
    >,
) {
    let now = time.elapsed();
    let mut waiting = Vec::new();
    let mut closed = 0;
    for (link, opened, ticketed) in &links {
        let opened = opened.map_or(now, |opened| opened.0);
        if now.saturating_sub(opened) >= JOIN_TIME {
            commands.entity(link).try_despawn();
            closed += 1;
        } else {
            waiting.push((!ticketed, opened, link));
        }
    }
    waiting.sort_unstable();
    for (place, (_, opened, link)) in waiting.into_iter().enumerate() {
        if place >= LINKS {
            commands.entity(link).try_despawn();
            closed += 1;
        } else {
            commands.entity(link).insert_if_new(Opened(opened));
        }
    }
    if closed > 0 {
        debug!("closed {closed} links that did not join");
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use lightyear::prelude::{PeerId, RemoteId};

    /// A clock at zero, and an endpoint to own the links.
    fn host() -> (App, Entity) {
        let mut app = App::new();
        app.init_resource::<Time<Real>>().add_systems(Last, close);
        // The first update of the real clock only starts it.
        advance(&mut app, 0);
        let endpoint = app.world_mut().spawn_empty().id();
        (app, endpoint)
    }

    fn advance(app: &mut App, seconds: u64) {
        app.world_mut()
            .resource_mut::<Time<Real>>()
            .update_with_duration(Duration::from_secs(seconds));
        app.update();
    }

    include!("cases/unjoined/a_link_closes_only_when_it_has_not_joined_in_time.rs");
    include!("cases/unjoined/excess_links_never_displace_an_accepted_ticket.rs");
}
