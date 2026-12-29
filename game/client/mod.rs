pub mod play;
pub mod rendering;

#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
pub(crate) use play::TrialFormation;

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
    let supervised = live_supervised();
    run_app(graphical_app(false, supervised, None), false, supervised)
}

pub(crate) fn run(config: ClientConfig) -> Result<(), String> {
    let origin = startup_trace_requested(live_supervised()).then(std::time::Instant::now);
    mark_startup_prefix(origin.as_ref(), "ordinary_entry");
    run_with_app(config, |supervised, script| {
        mark_startup_prefix(origin.as_ref(), "app_setup_begin");
        let app = ordinary_movement_app(supervised, script);
        mark_startup_prefix(origin.as_ref(), "app_setup_end");
        Ok(app)
    })
}

fn startup_trace_requested(supervised: bool) -> bool {
    supervised && std::env::var("WRECKSHOP_PRESENTATION_TRACE").as_deref() == Ok("1")
}

fn mark_startup_prefix(origin: Option<&std::time::Instant>, phase: &'static str) {
    let Some(origin) = origin else { return };
    let elapsed_ns = origin.elapsed().as_nanos();
    use std::io::Write;
    let _ = writeln!(
        std::io::stdout().lock(),
        "client_startup_prefix phase={phase} elapsed_ns={elapsed_ns}"
    );
}

#[cfg(all(windows, debug_assertions))]
#[derive(Resource)]
pub(crate) struct H11ClientA {
    pub run_id: u64,
    pub session_id: u64,
    pub capture_process: u64,
}

/// The separately authorized validation owner supplies the original A designation.
#[cfg(all(windows, debug_assertions))]
pub(crate) fn run_h11_client_a(
    config: ClientConfig,
    designation: H11ClientA,
) -> Result<(), String> {
    run_with_app(config, |supervised, script| {
        if !supervised {
            return Err("H11 requires the ordinary supervised Movement client".into());
        }
        let mut app = ordinary_movement_app(supervised, script);
        app.insert_resource(designation);
        Ok(app)
    })
}

fn ordinary_movement_app(supervised: bool, script: Option<play::Script>) -> App {
    let mut app = graphical_app(true, supervised, script);
    if startup_trace_requested(supervised) {
        install_startup_trace(&mut app);
    }
    app
}

#[cfg(target_os = "windows")]
pub(crate) struct D29PresenterSelection {
    pub binding: play::presenter_order::Binding,
    #[cfg(debug_assertions)]
    pub capture_host: u64,
    #[cfg(debug_assertions)]
    pub capture_process: u64,
}

#[cfg(target_os = "windows")]
pub(crate) struct D29PresenterRun {
    pub result: Result<(), String>,
    pub receipt: Option<play::presenter_order::PresenterReceipt>,
}

#[cfg(all(target_os = "windows", debug_assertions))]
impl D29PresenterRun {
    /// The selected ContactDenial owner supplies the existing diagnostic recorder
    /// after the ordinary client returns. The recorder acknowledges a complete line.
    pub(crate) fn finish_contact_denial(
        self,
        emit: impl FnOnce(&str) -> bool,
    ) -> (Result<(), String>, bool) {
        let recorded = self.result.is_ok()
            && self
                .receipt
                .and_then(play::presenter_order::PresenterReceipt::contact_denial_line)
                .is_some_and(|line| emit(&line));
        (self.result, recorded)
    }
}

/// Called by the owner of the explicitly selected ordinary supervised D29 case.
#[cfg(target_os = "windows")]
pub(crate) fn run_d29_presenter(
    config: ClientConfig,
    selection: D29PresenterSelection,
) -> D29PresenterRun {
    use play::presenter_order::{OriginalClient, arm};

    let binding = selection.binding;
    let mut retained = None;
    #[cfg(debug_assertions)]
    let load_script = play::Script::read_observed;
    #[cfg(not(debug_assertions))]
    let load_script = play::Script::read;
    let result = run_with_app_script_loader(config, load_script, |supervised, script| {
        if !supervised {
            return Err("D29 presenter requires the ordinary supervised Movement client".into());
        }

        let original = binding.attempt == 1
            && match binding.role {
                OriginalClient::A => script.is_some() && binding.script_sha256.is_some(),
                OriginalClient::B => script.is_none() && binding.script_sha256.is_none(),
            };
        #[cfg(debug_assertions)]
        let loaded = match binding.role {
            OriginalClient::A if original => {
                script.as_ref().and_then(play::Script::parsed_source_digest)
            }
            _ => None,
        };
        let mut app = ordinary_movement_app(supervised, script);
        #[cfg(debug_assertions)]
        if let Some(sha256) = loaded {
            app.insert_resource(play::capture::OriginalScriptLoad {
                run: binding.run,
                session: binding.session,
                host: selection.capture_host,
                process: selection.capture_process,
                sha256,
            });
        }
        if original {
            retained = arm(&mut app, supervised, binding);
        }
        Ok(app)
    });

    D29PresenterRun {
        result,
        receipt: retained.and_then(|receiver| receiver.try_recv().ok()),
    }
}

pub(crate) fn run_with_app(
    config: ClientConfig,
    build_app: impl FnOnce(bool, Option<play::Script>) -> Result<App, String>,
) -> Result<(), String> {
    run_with_app_script_loader(config, play::Script::read, build_app)
}
fn run_with_app_script_loader(
    config: ClientConfig,
    load_script: impl FnOnce(&std::path::Path) -> Result<play::Script, String>,
    build_app: impl FnOnce(bool, Option<play::Script>) -> Result<App, String>,
) -> Result<(), String> {
    let project = selection::resolve(&config.experience)?;
    if project.selection.mode.as_deref() != Some("movement") {
        return Err(format!(
            "experience {} has no live client mode",
            config.experience
        ));
    }
    let version = networking::ProjectVersion::from_project(&project)?;
    let script = config.script.as_deref().map(load_script).transpose()?;

    // The connection owner interprets and validates the native connection file.
    // This adapter passes the opaque result straight to Lightyear.
    let token = connection::read_ticket(&config.connection_file, config.server)
        .map_err(|_| "could not prepare the selected client connection".to_owned())?;
    let endpoint = NetcodeClient::new(Authentication::Token(token), NetcodeConfig::default())
        .map_err(|_| "could not initialize the selected client connection".to_owned())?;

    let supervised = live_supervised();
    let mut app = build_app(supervised, script)?;
    #[cfg(all(debug_assertions, feature = "gameplay-trial"))]
    let version = crate::runtime::launch::gameplay::project_version(&project, &app, version)?;
    app.insert_resource(version);
    app.insert_resource(project.selection);
    networking::start_client(&mut app, config.server, endpoint);
    run_app(app, true, supervised)
}

fn live_supervised() -> bool {
    // PF1 capture by itself does not select supervised controls.
    std::env::var_os("WRECKSHOP_LIVE_TRACE").is_some_and(|value| !value.is_empty())
}

fn graphical_app(movement_available: bool, supervised: bool, script: Option<play::Script>) -> App {
    compose_graphical_app(
        App::new(),
        movement_available,
        supervised,
        |app| {
            app.add_plugins(networking::register);
        },
        |app| {
            play::install(app, movement_available, supervised, script);
        },
    )
}

/// Compose the client for an already selected supervised development fixture.
/// The owner of the selected application installs its matching local consumer.
#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
pub(crate) fn graphical_trial_app<M: networking::TrialPayload>(
    script: Option<play::Script>,
    leg: crate::shared::trial::timeline::Leg,
    segment_tick: u64,
) -> Result<App, &'static str> {
    let mut app = App::new();
    crate::shared::trial::register_trial(&mut app, leg, segment_tick)?;
    Ok(compose_graphical_app(
        app,
        true,
        true,
        |app| {
            app.add_plugins(networking::register_trial_client::<M>);
        },
        |app| {
            play::install_trial(app, script, segment_tick);
        },
    ))
}

fn compose_graphical_app(
    mut app: App,
    movement_available: bool,
    supervised: bool,
    install_network: impl FnOnce(&mut App),
    install_play: impl FnOnce(&mut App),
) -> App {
    // The launcher retains this flag only for the EarlyMovement A client.
    let frame_control = cfg!(debug_assertions)
        && movement_available
        && supervised
        && std::env::var("WRECKSHOP_FRAME_CONTROL").is_ok_and(|value| value == "1")
        && std::env::var_os("WRECKSHOP_CLIENT_CAPTURE").is_some_and(|path| !path.is_empty())
        && std::env::var_os("WRECKSHOP_FRAME_DIR").is_some_and(|path| !path.is_empty());
    let presentation: fn(&mut App) = if frame_control {
        rendering::frame_control_presentation
    } else {
        rendering::presentation
    };

    app.add_plugins((platform_services, presentation));
    install_network(&mut app);
    install_play(&mut app);
    rendering::lane_presentation(&mut app);
    app
}

fn run_app(mut app: App, movement: bool, supervised: bool) -> Result<(), String> {
    play::leave::configure(&mut app)?;
    let capture = play::capture::configure(&mut app, movement, supervised)?;
    let image_capture = app
        .world()
        .get_resource::<rendering::FrameCaptureDrain>()
        .cloned();

    #[cfg(all(debug_assertions, feature = "gameplay-trial"))]
    let trial_receipt = app
        .world_mut()
        .get_resource_mut::<TrialFormation>()
        .map(|mut source| (source.arm_receipt(), capture.is_some()));

    mark_before_app_run(&mut app);
    let app_result = crate::app_result(app.run(), "the game");
    let pf1_result = capture.map_or(Ok(()), play::capture::finish);
    let image_result = image_capture.map_or(Ok(()), |handle| {
        handle
            .finish()
            .map_err(|error| format!("client image capture drain failed: {error}"))
    });
    #[cfg(all(debug_assertions, feature = "gameplay-trial"))]
    if let Some((receipt, capture_present)) = trial_receipt
        && let Err(error) = receipt.write(
            std::io::stdout().lock(),
            app_result.is_ok(),
            capture_present.then_some(pf1_result.is_ok()),
        )
    {
        use std::io::Write;
        let _ = writeln!(
            std::io::stderr().lock(),
            "client_trial_source_write_error {error}"
        );
    }
    let errors: Vec<_> = [app_result, pf1_result, image_result]
        .into_iter()
        .filter_map(Result::err)
        .collect();
    if errors.is_empty() {
        Ok(())
    } else {
        Err(errors.join(". "))
    }
}

#[derive(Resource)]
struct StartupTrace {
    origin: std::time::Instant,
    #[cfg(test)]
    phases: Vec<&'static str>,
}

impl StartupTrace {
    fn mark(&mut self, phase: &'static str) {
        println!(
            "client_startup_phase phase={phase} elapsed_ns={}",
            self.origin.elapsed().as_nanos(),
        );
        #[cfg(test)]
        self.phases.push(phase);
    }
}

fn mark_before_app_run(app: &mut App) {
    if let Some(mut trace) = app.world_mut().get_resource_mut::<StartupTrace>() {
        trace.mark("before_run");
    }
}

fn install_startup_trace(app: &mut App) {
    use bevy::{app::RunFixedMainLoopSystems, ecs::schedule::common_conditions::run_once};

    app.insert_resource(StartupTrace {
        origin: std::time::Instant::now(),
        #[cfg(test)]
        phases: Vec::new(),
    })
    .add_systems(PostStartup, |mut trace: ResMut<StartupTrace>| {
        trace.mark("post_startup");
    })
    .add_systems(
        First,
        (|mut trace: ResMut<StartupTrace>| trace.mark("first")).run_if(run_once),
    )
    .add_systems(
        RunFixedMainLoop,
        (
            (|mut trace: ResMut<StartupTrace>| trace.mark("before_fixed"))
                .after(RunFixedMainLoopSystems::BeforeFixedMainLoop)
                .before(RunFixedMainLoopSystems::FixedMainLoop)
                .run_if(run_once),
            (|mut trace: ResMut<StartupTrace>| trace.mark("after_fixed"))
                .after(RunFixedMainLoopSystems::FixedMainLoop)
                .before(RunFixedMainLoopSystems::AfterFixedMainLoop)
                .run_if(run_once),
        ),
    )
    .add_systems(
        Update,
        (|mut trace: ResMut<StartupTrace>| trace.mark("client_presentation_done"))
            .after(play::ClientPresentation)
            .run_if(run_once),
    )
    .add_systems(
        PostUpdate,
        (|mut trace: ResMut<StartupTrace>| trace.mark("post_update")).run_if(run_once),
    )
    .add_systems(
        Last,
        (|mut trace: ResMut<StartupTrace>| trace.mark("last")).run_if(run_once),
    );
}

#[cfg(test)]
mod startup_tests {
    use super::*;

    #[test]
    fn startup_trace_marks_stages_once_for_armed_app_only() {
        let mut ordinary = App::new();
        mark_before_app_run(&mut ordinary);
        ordinary.update();
        assert!(!ordinary.world().contains_resource::<StartupTrace>());

        let mut traced = App::new();
        traced.add_plugins(bevy::time::TimePlugin);
        traced.add_systems(
            Update,
            (|mut trace: ResMut<StartupTrace>| trace.mark("fixture_presentation"))
                .in_set(play::ClientPresentation)
                .run_if(bevy::ecs::schedule::common_conditions::run_once),
        );
        install_startup_trace(&mut traced);
        mark_before_app_run(&mut traced);
        traced.update();
        traced.update();
        assert_eq!(
            traced.world().resource::<StartupTrace>().phases.as_slice(),
            [
                "before_run",
                "post_startup",
                "first",
                "before_fixed",
                "after_fixed",
                "fixture_presentation",
                "client_presentation_done",
                "post_update",
                "last",
            ],
        );
    }
}
