mod client;
mod runtime;
mod server;
mod shared;

use bevy::prelude::*;

fn simulation(app: &mut App) {
    app.add_plugins((shared::physics::register, shared::networking::register));
}

fn main() -> Result<(), String> {
    let mut args = std::env::args_os().skip(1);
    if args.next().as_deref() == Some(std::ffi::OsStr::new("--catalog")) {
        let id = args.next();
        if args.next().is_some() {
            return Err("usage: wreckshop --catalog [experience-id | addon-id]".into());
        }
        let id = id.as_ref().map(|s| s.to_string_lossy());
        println!(
            "{}",
            runtime::addon_host::Catalog::builtin()?.describe(id.as_deref())?
        );
        return Ok(());
    }

    App::new()
        .add_plugins((
            client::platform_services,
            client::rendering::presentation,
            simulation,
        ))
        .run();
    Ok(())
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
