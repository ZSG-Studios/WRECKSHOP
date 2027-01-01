use super::{Control, InputIntent, Motion, NetworkSet, ProjectVersion, version::Announcement};
use bevy::prelude::*;
use lightyear::prelude::{Connected, LocalAddr};
use std::net::SocketAddr;

#[cfg(feature = "client")]
use lightyear::prelude::{
    Connect, Link, MessageReceiver, MessageSender, ReplicationReceiver, UdpIo,
    client::NetcodeClient,
};
#[cfg(feature = "server")]
use lightyear::{
    prelude::{
        MessageReceiver,
        server::{ClientOf, NetcodeServer, ServerUdpIo, Start},
    },
    transport::channel::ChannelKind,
};

/// Credentials and endpoint selection belong to the development connection layer.
/// Trigger start only after the plugin registry has finished building.
#[cfg(feature = "server")]
pub fn start_server(app: &mut App, bind: SocketAddr, netcode: NetcodeServer) -> Entity {
    let entity = app.world_mut().spawn_empty().id();
    let mut endpoint = Some(netcode);
    app.add_systems(PreStartup, report_protocol);
    app.add_systems(Startup, move |mut commands: Commands| {
        if let Some(server) = endpoint.take() {
            commands
                .entity(entity)
                .insert((server, LocalAddr(bind), ServerUdpIo));
            commands.trigger(Start { entity });
        }
    });
    entity
}

/// Install the client systems and reserve an empty entity for a later connection.
#[cfg(feature = "client")]
pub fn prepare_deferred_client(app: &mut App) -> Entity {
    app.add_systems(PostUpdate, announce_version.in_set(NetworkSet::Send));
    let entity = app.world_mut().spawn_empty().id();
    app.add_systems(PreStartup, report_protocol);
    entity
}

/// Install the transport and connect once the caller releases the prepared client.
#[cfg(feature = "client")]
pub fn connect_prepared_client(
    commands: &mut Commands,
    entity: Entity,
    server: SocketAddr,
    client: NetcodeClient,
) {
    let bind: SocketAddr = match server {
        SocketAddr::V4(_) => (std::net::Ipv4Addr::UNSPECIFIED, 0).into(),
        SocketAddr::V6(_) => (std::net::Ipv6Addr::UNSPECIFIED, 0).into(),
    };
    // NetcodeClient's insert hook sets PeerAddr from the prepared token.
    commands.entity(entity).insert((
        LocalAddr(bind),
        Link::default(),
        ReplicationReceiver,
        MessageReceiver::<super::protocol::UpdateRecord>::default(),
        UdpIo::default(),
        client,
    ));
    commands.entity(entity).trigger(Connect::from);
}

#[cfg(feature = "client")]
pub fn start_client(app: &mut App, server: SocketAddr, netcode: NetcodeClient) -> Entity {
    let entity = prepare_deferred_client(app);
    let mut endpoint = Some(netcode);
    app.add_systems(Startup, move |mut commands: Commands| {
        if let Some(client) = endpoint.take() {
            connect_prepared_client(&mut commands, entity, server, client);
        }
    });
    entity
}

pub(super) fn install(app: &mut App) {
    #[cfg(feature = "client")]
    app.add_systems(PostUpdate, send_inputs.in_set(NetworkSet::Send));
    #[cfg(feature = "server")]
    app.add_systems(
        PreUpdate,
        (
            receive_versions,
            receive_inputs::<InputIntent, super::ReceivedInput>,
        )
            .in_set(NetworkSet::Receive),
    );
}

#[cfg(feature = "server")]
pub(super) fn receive_versions(
    mut links: Query<
        (Entity, &mut MessageReceiver<Announcement>),
        (With<Connected>, With<ClientOf>),
    >,
    mut received: MessageWriter<super::ReceivedVersion>,
) {
    for (peer, mut receiver) in &mut links {
        for announcement in receiver.receive() {
            received.write(super::ReceivedVersion {
                peer,
                schema: announcement.schema,
                digest: announcement.digest,
            });
        }
    }
}

// Send once on each connection, before any baseline is available. The
// ordered control channel handles retransmission independently of movement.
#[cfg(feature = "client")]
fn announce_version(
    version: Res<ProjectVersion>,
    mut links: Query<&mut MessageSender<Announcement>, (Added<Connected>, With<NetcodeClient>)>,
) {
    for mut sender in &mut links {
        sender.send::<Control>(Announcement {
            schema: version.schema,
            digest: version.digest,
        });
    }
}

#[cfg(feature = "server")]
impl From<(Entity, InputIntent, bool)> for super::ReceivedInput {
    fn from((peer, input, reliable): (Entity, InputIntent, bool)) -> Self {
        Self {
            peer,
            input,
            reliable,
        }
    }
}

#[cfg(feature = "server")]
pub(super) fn receive_inputs<
    M: Send + Sync + 'static,
    R: bevy::prelude::Message + From<(Entity, M, bool)>,
>(
    mut links: Query<(Entity, &mut MessageReceiver<M>), (With<Connected>, With<ClientOf>)>,
    mut received: MessageWriter<R>,
) {
    for (peer, mut receiver) in &mut links {
        for packet in receiver.receive_with_tick() {
            let reliable = packet.channel_kind == ChannelKind::of::<Control>();
            if reliable || packet.channel_kind == ChannelKind::of::<Motion>() {
                received.write(R::from((peer, packet.data, reliable)));
            }
        }
    }
}

#[cfg(feature = "client")]
fn send_inputs(
    mut links: Query<&mut MessageSender<InputIntent>, (With<Connected>, With<NetcodeClient>)>,
    confirmed: Res<super::LastConfirmed>,
    mut inputs: MessageReader<InputIntent>,
    mut outcomes: MessageReader<super::InputOutcome>,
    mut recent: Local<std::collections::VecDeque<InputIntent>>,
) {
    let (Ok(mut sender), Some(last)) = (links.single_mut(), confirmed.0) else {
        recent.clear();
        inputs.clear();
        outcomes.clear();
        return;
    };
    recent.retain(|i| i.epoch == last.epoch && i.target_tick > last.state.tick);
    for reply in outcomes.read().filter(|o| o.epoch == last.epoch) {
        recent.retain(|i| i.sequence > reply.settled_through && i.sequence != reply.sequence);
    }
    for &input in inputs.read().filter(|i| i.epoch == last.epoch) {
        match input.action {
            super::Action::Take | super::Action::Release => {
                sender.send::<Control>(input);
                crate::client::play::trace_transport_queue(input, false);
            }
            super::Action::Move(_) => {
                // Retransmit original action keys, never synthesize a missing tick.
                if recent.len() == 8 {
                    recent.pop_front();
                }
                for &entry in recent.iter() {
                    sender.send::<Motion>(entry);
                    crate::client::play::trace_transport_queue(entry, true);
                }
                sender.send::<Motion>(input);
                crate::client::play::trace_transport_queue(input, false);
                recent.push_back(input);
            }
        }
    }
}

// Only live roles log protocol identity. The offline startup transcript is frozen.
fn report_protocol(
    version: Res<ProjectVersion>,
    mut messages: ResMut<lightyear::prelude::MessageRegistry>,
    mut channels: ResMut<lightyear::prelude::ChannelRegistry>,
    components: Res<bevy_replicon::prelude::ProtocolHash>,
) {
    println!(
        "movement_project schema={} tick_hz={} sha256={}",
        version.schema,
        super::TICK_HZ,
        version
            .digest
            .iter()
            .map(|byte| format!("{byte:02X}"))
            .collect::<String>()
    );
    // Replicon finalizes this reflected single-field resource in Plugin::finish.
    // Report only the actual value, never a substitute for missing evidence.
    use bevy::reflect::tuple_struct::GetTupleStructField;
    let Some(component_hash) = components.get_field::<u64>(0) else {
        error!("Replicon protocol hash unavailable");
        return;
    };
    println!(
        "movement_protocol tick_hz={} messages={:016x} channels={:016x} components={component_hash:016x}",
        super::TICK_HZ,
        messages.finish(),
        channels.finish()
    );
}
