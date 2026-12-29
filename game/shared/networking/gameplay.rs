//! Selected debug application only. Use the same value for both roles.
use super::protocol;
use crate::shared::trial::GameplayInput;
use bevy::prelude::*;

#[cfg(feature = "client")]
crate::shared::trial::bind_gameplay_input!(register_selected_messages);

fn register_selected_messages(app: &mut App) {
    protocol::register_with_input::<GameplayInput>(app);
}

#[cfg(feature = "server")]
pub(crate) fn register_gameplay_host(
    app: &mut App,
    leg: crate::shared::trial::timeline::Leg,
) -> Result<(), &'static str> {
    crate::shared::trial::register_trial_host(app, leg)?;
    super::register_with(app, register_selected_messages, install_selected_inputs);
    Ok(())
}

#[cfg(feature = "server")]
pub(crate) fn bind_gameplay_host(
    world: &mut World,
    choice: crate::runtime::launch::gameplay::Bound,
) -> Result<(), &'static str> {
    use crate::{
        server::live::gameplay::{Decoded, SelectedGame},
        shared::trial::TrialApplication,
    };
    if world.contains_resource::<SelectedGame>() {
        return Err("gameplay host already active");
    }
    if !world
        .get_resource::<Messages<Decoded>>()
        .is_some_and(|inputs| inputs.is_empty())
    {
        return Err("selected intake missing or occupied before binding");
    }
    let mut selection = world
        .get_resource_mut::<TrialApplication>()
        .ok_or("gameplay host not registered")?;
    let selected = SelectedGame::new(selection.leg(), choice.proposal().segment_tick)?;
    selection.bind(choice)?;
    world.insert_resource(selected);
    Ok(())
}
#[cfg(feature = "server")]
fn install_selected_inputs(app: &mut App) {
    use super::{
        NetworkSet,
        transport::{receive_inputs, receive_versions},
    };
    use crate::server::live::gameplay::Decoded;
    app.add_message::<Decoded>().add_systems(
        PreUpdate,
        (receive_versions, receive_inputs::<GameplayInput, Decoded>).in_set(NetworkSet::Receive),
    );
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::shared::networking::InputIntent;

    fn role_app() -> App {
        let mut app = App::new();
        app.add_plugins((
            MinimalPlugins,
            TransformPlugin,
            bevy::state::app::StatesPlugin,
        ));
        #[cfg(feature = "client")]
        app.add_plugins(crate::client::networking);
        #[cfg(feature = "server")]
        app.add_plugins(crate::server::sessions::networking);
        app
    }

    #[test]
    fn both_roles_register_the_selected_type() {
        use lightyear::prelude::AppMessageExt;
        let mut app = role_app();
        register_selected_messages(&mut app);
        assert!(app.is_message_registered::<GameplayInput>());
        assert!(!app.is_message_registered::<InputIntent>());
    }

    #[test]
    fn ordinary_registration_stays_separate() {
        use lightyear::prelude::AppMessageExt;
        let mut app = role_app();
        protocol::register(&mut app);
        assert!(app.is_message_registered::<InputIntent>());
        assert!(!app.is_message_registered::<GameplayInput>());
    }

    #[cfg(feature = "server")]
    #[test]
    fn accepted_window_installs_one_game_after_registration() {
        use crate::{
            runtime::launch::gameplay::{AnchorSource, HostStartup, Mode, Proposal},
            server::live::gameplay::SelectedGame,
            shared::trial::{TrialApplication, timeline::Leg},
        };
        let nz = |n| std::num::NonZeroU64::new(n).unwrap();
        let source = AnchorSource {
            run: nz(1),
            session: nz(2),
            host_process: nz(3),
            worker_process: nz(4),
            tick: nz(100),
            source_sequence: nz(5),
        };
        for (leg, mode, other) in [
            (Leg::Zero, Mode::Zero, Mode::Impaired),
            (Leg::Impaired, Mode::Impaired, Mode::Zero),
        ] {
            let proposal = Proposal {
                mode,
                source,
                anchor_tick: 500,
                segment_tick: 1312,
                final_tick: 1369,
            };
            let mut app = App::new();
            app.add_plugins((
                MinimalPlugins,
                TransformPlugin,
                bevy::state::app::StatesPlugin,
            ));
            register_gameplay_host(&mut app, leg).unwrap();
            assert!(register_gameplay_host(&mut app, leg).is_err());
            let world = app.world_mut();
            assert!(!world.contains_resource::<SelectedGame>());
            let mut wrong = HostStartup::unarmed(other);
            assert!(
                wrong
                    .bind(
                        Proposal {
                            mode: other,
                            ..proposal
                        },
                        source,
                        300,
                        101,
                        |b| bind_gameplay_host(world, b)
                    )
                    .is_err()
            );
            assert!(!world.contains_resource::<SelectedGame>());
            assert_eq!(world.resource::<TrialApplication>().segment_tick(), None);
            let mut startup = HostStartup::unarmed(mode);
            let accepted = startup
                .bind(proposal, source, 300, 101, |b| bind_gameplay_host(world, b))
                .unwrap();
            assert!(world.contains_resource::<SelectedGame>());
            assert!(bind_gameplay_host(world, accepted).is_err());
            assert_eq!(
                world.resource::<TrialApplication>().segment_tick(),
                Some(1312)
            );
        }
    }
}
