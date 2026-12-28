//! Common registration for the graphical client and headless authority.
pub mod connection;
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

pub fn register(app: &mut App) {
    #[cfg(feature = "client")]
    app.add_plugins(crate::client::networking);
    #[cfg(feature = "server")]
    app.add_plugins(crate::server::sessions::networking);
    protocol::register(app);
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
    transport::install(app);
    replication::install(app);
}
