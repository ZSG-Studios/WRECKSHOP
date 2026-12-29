//! Common registration for the graphical client and headless authority.
pub mod connection;
#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
mod gameplay;
#[cfg(all(debug_assertions, feature = "gameplay-trial", feature = "server"))]
pub(crate) use gameplay::{bind_gameplay_host, register_gameplay_host};
mod protocol;
mod replication;
mod transport;
mod version;

use bevy::prelude::*;
use lightyear::prelude::{MessageSystems, ReplicationSystems};
use std::time::Duration;

pub use protocol::*;
pub use transport::*;
pub use version::{ProjectVersion, ReceivedVersion};

pub const TICK_HZ: u32 = 60;
pub const TICK_DURATION: Duration =
    Duration::from_nanos((1_000_000_000 + TICK_HZ as u64 / 2) / TICK_HZ as u64);

#[derive(SystemSet, Clone, Copy, Debug, Eq, PartialEq, Hash)]
pub enum NetworkSet {
    Receive,
    Send,
}

#[cfg(all(debug_assertions, feature = "gameplay-trial", feature = "client"))]
mod trial_submission;
#[cfg(all(debug_assertions, feature = "gameplay-trial", feature = "client"))]
pub(crate) use trial_submission::{TrialPayload, register_trial_client};

pub fn register(app: &mut App) {
    register_with(app, protocol::register, transport::install);
}

fn register_with(app: &mut App, register_messages: fn(&mut App), install_inputs: fn(&mut App)) {
    #[cfg(feature = "client")]
    app.add_plugins(crate::client::networking);
    #[cfg(feature = "server")]
    app.add_plugins(crate::server::sessions::networking);
    register_messages(app);
    app.configure_sets(
        PreUpdate,
        NetworkSet::Receive
            .after(MessageSystems::Receive)
            .after(ReplicationSystems::Receive),
    )
    .configure_sets(
        PostUpdate,
        NetworkSet::Send
            .before(MessageSystems::Send)
            .before(ReplicationSystems::Send),
    );
    install_inputs(app);
    replication::install(app);
}
