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
    run_with_app(config, || Ok(ordinary_app()))
}

#[cfg(all(
    feature = "server",
    target_os = "windows",
    debug_assertions,
    not(feature = "gameplay-trial")
))]
#[derive(bevy::prelude::Resource)]
struct H11Startup {
    expected: crate::shared::diagnostics::CaptureIdentity,
    open_seconds: std::num::NonZeroU32,
}

#[cfg(all(
    feature = "server",
    target_os = "windows",
    debug_assertions,
    not(feature = "gameplay-trial")
))]
pub(crate) fn run_with_h11(
    config: ServerConfig,
    expected: crate::shared::diagnostics::CaptureIdentity,
    open_seconds: std::num::NonZeroU32,
) -> Result<(), String> {
    run_with_app(config, || {
        let mut app = ordinary_app();
        app.insert_resource(H11Startup {
            expected,
            open_seconds,
        });
        Ok(app)
    })
}

#[cfg(feature = "server")]
pub(crate) fn run_with_app(
    config: ServerConfig,
    build_app: impl FnOnce() -> Result<bevy::app::App, String>,
) -> Result<(), String> {
    #[cfg(all(windows, debug_assertions))]
    return run_with_app_selection(config, build_app, None);
    #[cfg(not(all(windows, debug_assertions)))]
    run_with_app_selection(config, build_app)
}

/// Ordinary Host with requested profiles supplied by trusted local setup.
#[cfg(feature = "server")]
pub(crate) fn run_with_profiles(
    config: ServerConfig,
    profiles: sessions::profiles::RequestedProfiles,
) -> Result<(), String> {
    run_with_app(config, || {
        let mut app = ordinary_app();
        app.insert_resource(profiles);
        Ok(app)
    })
}

#[cfg(all(feature = "server", windows, debug_assertions))]
pub(crate) fn run_with_contact_denial(
    config: ServerConfig,
    selection: crate::runtime::launch::contact_denial_startup::ContactDenialHostSelection,
) -> Result<(), String> {
    run_with_app_selection(config, || Ok(ordinary_app()), Some(selection))
}

#[cfg(feature = "server")]
fn run_with_app_selection(
    config: ServerConfig,
    build_app: impl FnOnce() -> Result<bevy::app::App, String>,
    #[cfg(all(windows, debug_assertions))] contact: Option<
        crate::runtime::launch::contact_denial_startup::ContactDenialHostSelection,
    >,
) -> Result<(), String> {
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
    let policy_text = authority::issuer::read_policy(&config.session_dir.join("policy.toml"))
        .map_err(|_| "live movement requires an explicit session policy.toml")?;
    let policy = authority::SessionPolicy::parse(&policy_text)
        .map_err(|_| "live session policy was refused")?;
    let mut app = build_app()?;
    #[cfg(all(debug_assertions, feature = "gameplay-trial"))]
    let version = crate::runtime::launch::gameplay::project_version(&project, &app, version)?;
    let module = project
        .module
        .ok_or("live movement is missing its resolved guest")?;
    app.insert_resource(project.selection);
    app.insert_resource(policy)
        .insert_resource(requested)
        .insert_resource(version);
    authority::install(&mut app)?;
    #[cfg(all(windows, debug_assertions))]
    if let Some(selection) = contact {
        selection.arm(app.world_mut())?;
    }
    live::require_reviewed_edges(&app)?;
    sessions::stop::install(&mut app)?;

    let mut credentials = ServerCredentials::load_session(&config.session_dir)
        .map_err(|_| "could not load the provisioned live session")?;
    let controls = {
        #[cfg(all(target_os = "windows", debug_assertions))]
        {
            if app
                .world_mut()
                .remove_resource::<OrdinaryFullControlExercise>()
                .is_some()
            {
                authority::controls::install_for_exercise(
                    &mut app,
                    &config.session_dir,
                    &module,
                    authority::controls::ControlExercise::D29Display,
                )?
            } else {
                authority::controls::install(&mut app, &config.session_dir, &module)?
            }
        }
        #[cfg(not(all(target_os = "windows", debug_assertions)))]
        {
            authority::controls::install(&mut app, &config.session_dir, &module)?
        }
    };
    let installed = live::install(&mut app, &config, module, &credentials);
    #[cfg(all(
        target_os = "windows",
        debug_assertions,
        not(feature = "gameplay-trial")
    ))]
    let installed = installed.and_then(|()| {
        if let Some(h11) = app.world_mut().remove_resource::<H11Startup>() {
            live::arm_h11(&mut app, h11.expected, h11.open_seconds)?;
        }
        Ok(())
    });
    if let Err(error) = installed {
        let _ = credentials.cleanup();
        return Err(error);
    }
    let associations = app
        .world()
        .resource::<authority::issuer::IssuedAttempts>()
        .clone();
    let issuer = authority::issuer::LocalIssuer::start(
        &config.session_dir,
        credentials,
        controls,
        associations,
    )?;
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
    let mut app = ordinary_app();
    app.insert_resource(selection);
    app
}

#[cfg(feature = "server")]
fn ordinary_app() -> bevy::app::App {
    let mut app = begin_role_app();
    app.add_plugins(crate::shared::networking::register);
    finish_role_app(&mut app);
    app
}

#[cfg(all(feature = "server", target_os = "windows", debug_assertions))]
#[derive(bevy::prelude::Resource)]
struct OrdinaryFullControlExercise;

#[cfg(all(feature = "server", target_os = "windows", debug_assertions))]
pub(crate) fn ordinary_full_app(
    selection: crate::runtime::launch::ordinary_full_fixture::OrdinaryFullSelection,
) -> bevy::app::App {
    let mut app = ordinary_app();
    live::ordinary_full::select(app.world_mut(), selection);
    app.insert_resource(OrdinaryFullControlExercise);
    app
}

#[cfg(all(feature = "server", debug_assertions, feature = "gameplay-trial"))]
pub(crate) fn gameplay_app(
    leg: crate::shared::trial::timeline::Leg,
) -> Result<bevy::app::App, &'static str> {
    let mut app = begin_role_app();
    crate::shared::networking::register_gameplay_host(&mut app, leg)?;
    finish_role_app(&mut app);
    Ok(app)
}

#[cfg(feature = "server")]
fn begin_role_app() -> bevy::app::App {
    use bevy::{prelude::*, state::app::StatesPlugin};

    let mut app = App::new();
    app.add_plugins((
        MinimalPlugins,
        TransformPlugin,
        StatesPlugin,
        sessions::lifecycle,
    ));
    app
}

#[cfg(feature = "server")]
fn finish_role_app(app: &mut bevy::app::App) {
    app.add_plugins((crate::shared::physics::lane::register, simulation::register));
}
