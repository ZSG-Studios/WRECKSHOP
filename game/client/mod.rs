pub mod rendering;

use bevy::prelude::*;
use lightyear::prelude::client::ClientPlugins;

/// Optional desktop integration. Local play never requires a Steam session.
pub fn platform_services(_app: &mut App) {
    #[cfg(all(
        feature = "steam",
        any(target_os = "windows", target_os = "linux", target_os = "macos")
    ))]
    match bevy_steamworks::SteamworksPlugin::init() {
        Ok(plugin) => {
            // Own initialization and callbacks here. Do not also call
            // Lightyear's add_steam_resources when enabling Steam transport.
            _app.add_plugins(plugin);
        }
        Err(error) => eprintln!("Steam unavailable, continuing locally: {error:?}"),
    }
}

pub fn networking(app: &mut App) {
    app.add_plugins(ClientPlugins::default());
}
