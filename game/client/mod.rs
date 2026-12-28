pub mod play;
pub mod rendering;

use crate::{
    runtime::{launch::ClientConfig, selection},
    shared::networking::{self, TICK_DURATION, connection},
};
use bevy::prelude::*;
use lightyear::prelude::{
    Authentication,
    client::{ClientPlugins, NetcodeClient, NetcodeConfig},
};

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
    app.add_plugins(ClientPlugins {
        tick_duration: TICK_DURATION,
    });
}

pub(crate) fn run_blank() -> Result<(), String> {
    run_app(graphical_app(false, false, None))
}

pub(crate) fn run(config: ClientConfig) -> Result<(), String> {
    let project = selection::resolve(&config.experience)?;
    if project.selection.mode.as_deref() != Some("movement") {
        return Err(format!(
            "experience {} has no live client mode",
            config.experience
        ));
    }
    let version = networking::ProjectVersion::from_project(&project)?;
    let script = config
        .script
        .as_deref()
        .map(play::Script::read)
        .transpose()?;

    // The connection owner interprets and validates the native connection file.
    // This adapter passes the opaque result straight to Lightyear.
    let token = connection::read_ticket(&config.connection_file, config.server)
        .map_err(|_| "could not prepare the selected client connection".to_owned())?;
    let endpoint = NetcodeClient::new(Authentication::Token(token), NetcodeConfig::default())
        .map_err(|_| "could not initialize the selected client connection".to_owned())?;

    // The live runner already specifies the project and supervises this process.
    // Capture alone remains compatible with normal manual play.
    let supervised =
        std::env::var_os("WRECKSHOP_LIVE_TRACE").is_some_and(|value| !value.is_empty());
    let mut app = graphical_app(true, supervised, script);
    app.insert_resource(version);
    app.insert_resource(project.selection);
    networking::start_client(&mut app, config.server, endpoint);
    run_app(app)
}

fn graphical_app(movement_available: bool, supervised: bool, script: Option<play::Script>) -> App {
    let mut app = App::new();
    app.add_plugins((
        platform_services,
        rendering::presentation,
        networking::register,
    ));
    play::install(&mut app, movement_available, supervised, script);
    rendering::lane_presentation(&mut app);
    app
}

fn run_app(mut app: App) -> Result<(), String> {
    play::leave::configure(&mut app)?;
    let capture = play::capture::configure(&mut app)?;
    let result = crate::app_result(app.run(), "the game");
    let finished = capture.map_or(Ok(()), play::capture::finish);
    match (result, finished) {
        (Err(game), Err(capture)) => Err(format!("{game}. {capture}")),
        (Err(error), _) | (_, Err(error)) => Err(error),
        (Ok(()), Ok(())) => Ok(()),
    }
}
