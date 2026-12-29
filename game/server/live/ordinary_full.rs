use bevy::prelude::World;

use crate::{
    runtime::launch::ordinary_full_fixture::OrdinaryFullSelection, shared::diagnostics::Role,
};

use super::{
    Sink,
    full_display_handoff::{
        FullDisplayHandoff, NativeHostScope, deliver_to_host, prepare_for_host,
    },
};

/// Store the already reviewed selection on the ordinary Full app before live install.
pub(in crate::server) fn select(world: &mut World, selection: OrdinaryFullSelection) {
    world.insert_non_send(selection);
}

pub(super) struct HostDisplay {
    selection: OrdinaryFullSelection,
    scope: NativeHostScope,
    handoff: FullDisplayHandoff,
    result: Option<Result<(), String>>,
}

impl HostDisplay {
    pub(super) fn arm_selected(world: &mut World) -> Result<(), String> {
        let Some(selection) = world.remove_non_send::<OrdinaryFullSelection>() else {
            return Ok(());
        };
        let actual = world
            .get_resource::<Sink>()
            .ok_or("Ordinary Full requires its native Host capture")?
            .identity();
        let scope = NativeHostScope {
            run: actual.run_id.to_string(),
            session: actual.session_id.to_string(),
            host: actual.process,
        };
        let selected = selection.host_scope();
        if !matches!(actual.role, Role::Authority)
            || actual.run_id == 0
            || actual.session_id == 0
            || actual.process == 0
            || selected.run != scope.run
            || selected.session != scope.session
            || selected.host != scope.host
        {
            return Err("Ordinary Full startup differs from its native Host scope".into());
        }
        let handoff = prepare_for_host(world, selection.scenario_sha256())?;
        world.insert_non_send(Self {
            selection,
            scope,
            handoff,
            result: None,
        });
        Ok(())
    }

    pub(super) fn between_updates(&mut self, world: &mut World) {
        if self.result.is_some() {
            return;
        }
        self.result = match self.selection.take_ready_request() {
            Ok(None) => None,
            Ok(Some(ready)) => Some(
                deliver_to_host(world, &mut self.handoff, &self.scope, ready)
                    .map_err(str::to_owned)
                    .and_then(|verdict| {
                        self.selection
                            .submit_native_verdict(verdict)
                            .map_err(|error| error.to_string())
                    }),
            ),
            Err(error) => Some(Err(error)),
        };
    }

    pub(super) fn finish(self) -> Result<(), String> {
        self.result
            .ok_or("Ordinary Full native application verdict unavailable")?
    }
}
