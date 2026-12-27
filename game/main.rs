mod client;
mod runtime;
mod server;
mod shared;

use bevy::prelude::*;
use std::{ffi::OsString, path::PathBuf};

const USAGE: &str = "usage: wreckshop [--catalog [experience-id | addon-id] | --startup <packages> <experience-id>]";

/// What the command line asked for. Anything unrecognized is an error, so a
/// mistyped flag never opens the game.
enum Launch {
    Window,
    Catalog(Option<String>),
    Startup {
        packages: PathBuf,
        experience: String,
    },
}

impl Launch {
    fn parse(args: &[OsString]) -> Result<Self, String> {
        let Some((flag, rest)) = args.split_first() else {
            return Ok(Self::Window);
        };
        match (flag.to_str(), rest) {
            (Some("--catalog"), []) => Ok(Self::Catalog(None)),
            (Some("--catalog"), [id]) => Ok(Self::Catalog(Some(id.to_string_lossy().into_owned()))),
            (Some("--catalog"), _) => {
                Err("usage: wreckshop --catalog [experience-id | addon-id]".into())
            }
            (Some("--startup"), [packages, experience]) => Ok(Self::Startup {
                packages: packages.into(),
                experience: experience.to_string_lossy().into_owned(),
            }),
            _ => Err(USAGE.into()),
        }
    }
}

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
        Launch::Window => {
            let mut app = App::new();
            app.add_plugins((
                client::platform_services,
                client::rendering::presentation,
                simulation,
            ));
            app_result(app.run(), "the game")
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
