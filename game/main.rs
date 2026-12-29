#[cfg(any(
    all(feature = "client", feature = "server"),
    not(any(feature = "client", feature = "server"))
))]
compile_error!("build wreckshop with exactly one role feature: client or server");

#[cfg(feature = "client")]
mod client;
mod runtime;
mod server;
mod shared;

use bevy::prelude::*;
use runtime::launch::Launch;

fn simulation(app: &mut App) {
    app.add_plugins((shared::physics::register, shared::networking::register));
}

/// A failed app must not exit with code 0.
fn app_result(exit: AppExit, name: &str) -> Result<(), String> {
    match exit {
        AppExit::Success => Ok(()),
        AppExit::Error(code) => Err(format!("{name} ended with code {code}")),
    }
}

fn main() -> Result<(), String> {
    let args: Vec<_> = std::env::args_os().skip(1).collect();
    #[cfg(all(windows, debug_assertions))]
    runtime::launch::contact_denial_startup::validate_entry(&args)?;
    #[cfg(all(windows, debug_assertions))]
    runtime::launch::h11_startup::validate_entry(&args)?;
    #[cfg(all(target_os = "windows", debug_assertions, feature = "gameplay-trial"))]
    if let Some(selected) = runtime::launch::gameplay_entry::take_selected_startup(&args)? {
        return selected.run();
    }

    match Launch::parse(&args)? {
        #[cfg(feature = "client")]
        Launch::Local => {
            // Fail before opening a window if the selected project cannot supply Blank.
            runtime::selection::resolve("blank")?;
            client::run_blank()
        }
        #[cfg(feature = "client")]
        Launch::Join(config) => {
            // A joined client begins in the same Blank shell before selecting movement.
            runtime::selection::resolve("blank")?;
            #[cfg(all(target_os = "windows", debug_assertions))]
            if let Some(selection) =
                runtime::launch::contact_denial_startup::take_presenter_selection(&config)?
            {
                use std::io::Write;

                let run = client::run_d29_presenter(config, selection);
                let (result, recorded) = run.finish_contact_denial(|line| {
                    let mut output = std::io::stdout().lock();
                    output
                        .write_all(line.as_bytes())
                        .and_then(|()| output.flush())
                        .is_ok()
                });
                result?;
                return if recorded {
                    Ok(())
                } else {
                    Err("D29 presenter evidence was not recorded".into())
                };
            }
            #[cfg(all(windows, debug_assertions, not(feature = "gameplay-trial")))]
            if let Some(original_a) = runtime::launch::h11_startup::take_client_a(&config)? {
                return client::run_h11_client_a(config, original_a);
            }
            client::run(config)
        }
        #[cfg(feature = "server")]
        Launch::Host(config) => {
            #[cfg(all(target_os = "windows", debug_assertions))]
            {
                use runtime::launch::ordinary_full_startup::{
                    run_with_ordinary_full_selection, take_supplied_selection,
                };

                #[cfg(not(feature = "gameplay-trial"))]
                if let Some(original_host) = runtime::launch::h11_startup::take_host(&config)? {
                    // Fixed reviewed Open+30s exercise. No wait or re-timing at the tick.
                    return server::run_with_h11(config, original_host,
                        std::num::NonZeroU32::new(30).ok_or("H11 fixed duration unavailable")?);
                }
                let selection = take_supplied_selection(&config)?;
                let contact =
                    runtime::launch::contact_denial_startup::take_host_selection(&config)?;
                if selection.is_some() && contact.is_some() {
                    return Err("Conflicting original developer selections".into());
                }
                if let Some(contact) = contact {
                    server::run_with_contact_denial(config, contact)
                } else {
                    run_with_ordinary_full_selection(config, selection)
                }
            }
            #[cfg(not(all(target_os = "windows", debug_assertions)))]
            {
                server::run(config)
            }
        }
        #[cfg(feature = "server")]
        Launch::Provision(request_file) => {
            shared::networking::connection::run_provision(&request_file)
        }
        Launch::Catalog(id) => {
            let catalog = runtime::addon_host::Catalog::builtin()?;
            println!("{}", catalog.describe(id.as_deref())?);
            Ok(())
        }
        Launch::Startup {
            packages,
            experience,
        } => runtime::startup::run(&packages, &experience),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use bevy::state::app::StatesPlugin;
    use bevy_rapier2d::prelude as physics2d;
    use bevy_rapier3d::prelude as physics3d;

    #[test]
    fn physics_and_network_plugins_update_without_a_window_or_connection() {
        let mut app = App::new();
        app.add_plugins((MinimalPlugins, TransformPlugin, StatesPlugin, simulation));
        app.finish();
        app.cleanup();
        app.update();
        app.update();

        let world = app.world_mut();
        let mut contexts_2d = world.query::<&physics2d::DefaultRapierContext>();
        let mut contexts_3d = world.query::<&physics3d::DefaultRapierContext>();
        assert_eq!(contexts_2d.iter(world).count(), 1);
        assert_eq!(contexts_3d.iter(world).count(), 1);
    }
}
