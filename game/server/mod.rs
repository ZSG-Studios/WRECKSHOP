pub mod sessions;

#[cfg(feature = "server")]
pub(crate) mod authority;
#[cfg(feature = "server")]
pub(crate) mod live;
#[cfg(feature = "server")]
pub mod simulation;

#[cfg(feature = "server")]
use crate::runtime::launch::ServerConfig;

#[cfg(feature = "server")]
pub fn run(config: ServerConfig) -> Result<(), String> {
    use crate::shared::networking::connection::ServerCredentials;

    let project = crate::runtime::selection::resolve(&config.experience)?;
    if project.selection.experience != "movement" {
        return Err(format!(
            "experience {} is not enabled for Stage 1 live hosting",
            project.selection.experience
        ));
    }
    let version = crate::shared::networking::ProjectVersion::from_project(&project)?;
    let requested = authority::RequestedGrants::from_names(
        &project
            .module
            .as_ref()
            .ok_or("live movement is missing its resolved guest")?
            .requested,
    )?;
    let module = project
        .module
        .ok_or("live movement is missing its resolved guest")?;
    let policy_text = authority::issuer::read_policy(&config.session_dir.join("policy.toml"))
        .map_err(|_| "live movement requires an explicit session policy.toml")?;
    let policy = authority::SessionPolicy::parse(&policy_text)
        .map_err(|_| "live session policy was refused")?;
    let mut app = app(project.selection);
    app.insert_resource(policy)
        .insert_resource(requested)
        .insert_resource(version);
    authority::install(&mut app)?;
    live::require_reviewed_edges(&app)?;
    sessions::stop::install(&mut app)?;

    let mut credentials = ServerCredentials::load_session(&config.session_dir)
        .map_err(|_| "could not load the provisioned live session")?;
    let controls = authority::controls::install(&mut app, &config.session_dir, &module)?;
    if let Err(error) = live::install(&mut app, &config, module, &credentials) {
        let _ = credentials.cleanup();
        return Err(error);
    }
    let issuer = authority::issuer::LocalIssuer::start(&config.session_dir, credentials, controls)?;
    let result = crate::app_result(app.run(), "the live authority");
    let cleanup = issuer.finish();
    match (result, cleanup) {
        (Ok(()), Ok(())) => Ok(()),
        (Err(error), Ok(())) => Err(error),
        (Ok(()), Err(_)) => Err("live credential cleanup failed".into()),
        (Err(error), Err(_)) => Err(format!("{error}; live credential cleanup also failed")),
    }
}

#[cfg(feature = "server")]
pub(crate) fn app(selection: crate::runtime::addon_host::Selection) -> bevy::app::App {
    use crate::shared::{networking, physics::lane};
    use bevy::{prelude::*, state::app::StatesPlugin};

    let mut app = App::new();
    app.add_plugins((
        MinimalPlugins,
        TransformPlugin,
        StatesPlugin,
        sessions::lifecycle,
        networking::register,
        lane::register,
        simulation::register,
    ));
    app.insert_resource(selection);
    app
}
