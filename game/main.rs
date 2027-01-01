#[cfg(any(
    all(feature = "client", feature = "server"),
    not(any(feature = "client", feature = "server"))
))]
compile_error!("build wreckshop with exactly one role feature: client or server");

// Track the registered server input snapshot even if replacement source bytes
// retain timestamps older than Cargo's persisted fingerprint.
#[cfg(all(test, windows, feature = "server"))]
const _SERVER_TEST_INPUT_SHA256: Option<&str> = option_env!("WRECKSHOP_TEST_SERVER_INPUT_SHA256");

#[cfg(all(test, windows, feature = "client"))]
const _CLIENT_TEST_INPUT_SHA256: Option<&str> = option_env!("WRECKSHOP_TEST_CLIENT_INPUT_SHA256");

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

/// The Host session these arguments name, also behind the trial fixture prefix.
#[cfg(all(feature = "server", any(windows, test)))]
fn named_host(args: &[std::ffi::OsString]) -> Option<runtime::launch::ServerConfig> {
    let tail = if args.first().is_some_and(|v| v == "--gameplay-fixture") {
        args.get(4..)?
    } else {
        args
    };
    match Launch::parse(tail).ok()? {
        Launch::Host(config) => Some(config),
        #[cfg(windows)]
        Launch::HostWithProfiles { config, .. } => Some(config),
        _ => None,
    }
}

/// A refusal before the launch dispatch still removes a named Host's credential files.
#[cfg(all(feature = "server", any(windows, test)))]
pub(crate) fn before_dispatch<T>(
    args: &[std::ffi::OsString],
    step: Result<T, String>,
) -> Result<T, String> {
    match named_host(args) {
        Some(config) => server::before_start(&config, step),
        None => step,
    }
}

#[cfg(all(not(feature = "server"), windows, debug_assertions))]
fn before_dispatch<T>(_args: &[std::ffi::OsString], step: Result<T, String>) -> Result<T, String> {
    step
}

/// Share the ordinary profile/selected-route check without reading process state.
#[cfg(all(windows, feature = "server"))]
pub(crate) fn validate_profile_selection(
    args: &[std::ffi::OsString],
    selection_present: bool,
) -> Result<(), String> {
    let direct = args.first().is_some_and(|v| v == "--host")
        && args.get(4).is_some_and(|v| v == "--requested-profiles");
    let wrapped = args.first().is_some_and(|v| v == "--gameplay-fixture")
        && args.get(4).is_some_and(|v| v == "--host")
        && args.get(8).is_some_and(|v| v == "--requested-profiles");
    if wrapped || (direct && selection_present) {
        return Err("requested profiles require ordinary Host startup".into());
    }
    Ok(())
}

fn main() -> Result<(), String> {
    let args: Vec<_> = std::env::args_os().skip(1).collect();
    // PRIVATE WS-310 proposal: refuse mixed/unsupported selection before legacy early returns.
    let deadline_entry = runtime::launch::protocol_deadline_startup::validate_entry(&args);
    #[cfg(all(windows, feature = "server"))]
    before_dispatch(&args, deadline_entry)?;
    #[cfg(not(all(windows, feature = "server")))]
    deadline_entry?;
    #[cfg(all(windows, feature = "server"))]
    {
        let selection_present = [
            "WRECKSHOP_H11_SELECTION",
            "WRECKSHOP_CONTACT_DENIAL_SELECTION",
            "WRECKSHOP_ORDINARY_FULL_SELECTION",
        ].iter().any(|field| std::env::var_os(field).is_some());
        before_dispatch(&args, validate_profile_selection(&args, selection_present))?;
    }
    #[cfg(all(windows, debug_assertions))]
    before_dispatch(
        &args,
        runtime::launch::contact_denial_startup::validate_entry(&args),
    )?;
    #[cfg(all(windows, debug_assertions))]
    before_dispatch(&args, runtime::launch::h11_startup::validate_entry(&args))?;
    #[cfg(all(target_os = "windows", debug_assertions, feature = "gameplay-trial"))]
    if let Some(selected) = before_dispatch(
        &args,
        runtime::launch::gameplay_entry::take_selected_startup(&args),
    )? {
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
            #[cfg(all(windows, debug_assertions, feature = "client", not(any(feature = "gameplay-trial", feature = "test-incompatible-client"))))]
            if let Some(selected) = runtime::launch::steady_initial_start::take(&config)? {
                return runtime::launch::run_selected_steady_initial(config, selected);
            }
            #[cfg(all(target_os = "windows", debug_assertions))]
            if let Some(selection) =
                runtime::launch::contact_denial_startup::take_presenter_selection(&config)?
            {
                use std::io::Write;

                let run = client::run_d29_presenter(config, selection);
                return run.finish_contact_denial(|line| {
                    let mut output = std::io::stdout().lock();
                    output
                        .write_all(line.as_bytes())
                        .map_err(|error| format!("D29 presenter stdout write failed: {error}"))?;
                    output.flush()
                        .map_err(|error| format!("D29 presenter stdout flush failed: {error}"))
                });
            }
            #[cfg(all(windows, debug_assertions, not(feature = "gameplay-trial")))]
            if let Some(original_a) = runtime::launch::h11_startup::take_client_a(&config)? {
                return client::run_h11_client_a(config, original_a);
            }
            client::run(config)
        }
        #[cfg(all(windows, feature = "server"))]
        Launch::HostWithProfiles { config, profiles_file } => {
            let profiles = server::before_start(
                &config,
                runtime::launch::requested_profiles::load(&profiles_file),
            )?;
            server::run_with_profiles(config, profiles)
        }
        #[cfg(feature = "server")]
        Launch::Host(config) => {
            #[cfg(all(target_os = "windows", target_arch = "x86_64", debug_assertions,
                not(any(feature = "gameplay-trial", feature = "test-incompatible-client"))))]
            if let Some(admitted) = server::before_start(
                &config,
                runtime::launch::protocol_deadline_startup::take_host(&config),
            )? {
                return server::run_with_deadline_capture(config, admitted);
            }
            #[cfg(all(target_os = "windows", debug_assertions))]
            {
                use runtime::launch::ordinary_full_startup::{
                    run_with_ordinary_full_selection, take_supplied_selection,
                };

                #[cfg(not(feature = "gameplay-trial"))]
                if let Some(original_host) = server::before_start(
                    &config,
                    runtime::launch::h11_startup::take_host(&config),
                )? {
                    // Fixed reviewed Open+30s exercise. No wait or re-timing at the tick.
                    return server::run_with_h11(config, original_host,
                        std::num::NonZeroU32::new(30).ok_or("H11 fixed duration unavailable")?);
                }
                let selection = server::before_start(&config, take_supplied_selection(&config))?;
                let contact = server::before_start(
                    &config,
                    runtime::launch::contact_denial_startup::take_host_selection(&config),
                )?;
                if selection.is_some() && contact.is_some() {
                    return server::before_start(
                        &config,
                        Err("Conflicting original developer selections".into()),
                    );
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

    include!("cases/main/physics_and_network_plugins_update_without_a_window_or_connection.rs");
}
