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
            client::run(config)
        }
        #[cfg(feature = "server")]
        Launch::Host(config) => server::run(config),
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
