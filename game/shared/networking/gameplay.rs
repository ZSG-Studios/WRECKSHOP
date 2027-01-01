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

    fn assert_selected_registration() {
        use lightyear::prelude::AppMessageExt;
        let mut app = role_app();
        register_selected_messages(&mut app);
        assert!(app.is_message_registered::<GameplayInput>());
        assert!(!app.is_message_registered::<InputIntent>());
    }

    fn assert_ordinary_registration() {
        use lightyear::prelude::AppMessageExt;
        let mut app = role_app();
        protocol::register(&mut app);
        assert!(app.is_message_registered::<InputIntent>());
        assert!(!app.is_message_registered::<GameplayInput>());
    }

    #[cfg(all(feature = "client", not(feature = "test-incompatible-client")))]
    include!("cases/gameplay/client/both_roles_register_the_selected_type.rs");
    #[cfg(feature = "test-incompatible-client")]
    include!("cases/gameplay/incompatible-client/both_roles_register_the_selected_type.rs");
    #[cfg(feature = "server")]
    include!("cases/gameplay/server/both_roles_register_the_selected_type.rs");

    #[cfg(all(feature = "client", not(feature = "test-incompatible-client")))]
    include!("cases/gameplay/client/ordinary_registration_stays_separate.rs");
    #[cfg(feature = "test-incompatible-client")]
    include!("cases/gameplay/incompatible-client/ordinary_registration_stays_separate.rs");
    #[cfg(feature = "server")]
    include!("cases/gameplay/server/ordinary_registration_stays_separate.rs");

    #[cfg(feature = "server")]
    include!("cases/gameplay/accepted_window_installs_one_game_after_registration.rs");
}
