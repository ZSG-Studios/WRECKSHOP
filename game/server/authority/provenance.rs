//! Passive ordinary selected-input provenance. Never participates in decisions.
use super::{Action, Commit};
use std::collections::HashMap;

pub(in crate::server) use crate::server::live::{CollectedInput, TakeApplied};

#[derive(Clone, Copy)]
struct MotionOrigin {
    request: u64,
    tick: u64,
    direction: i32,
    source: CollectedInput,
}
#[derive(Default)]
pub(super) struct Provenance {
    selected: HashMap<u64, CollectedInput>,
    prepared: Option<MotionOrigin>,
    committed: Option<MotionOrigin>,
    takes: Vec<TakeApplied>,
}
impl Provenance {
    pub fn clear_tick(&mut self) {
        self.selected.clear();
        self.prepared = None;
        self.committed = None;
        self.takes.clear();
    }
    pub fn release(&mut self, player: u64) {
        self.selected.remove(&player);
    }
    pub fn select(&mut self, player: u64, source: Option<CollectedInput>) {
        if let Some(source) = source {
            self.selected.insert(player, source);
        } else {
            self.selected.remove(&player);
        }
    }
    pub fn took(&mut self, value: TakeApplied) {
        self.takes.push(value);
    }
    pub fn drain_takes(&mut self) -> Vec<TakeApplied> {
        std::mem::take(&mut self.takes)
    }
    pub fn prepared(&mut self, player: u64, request: u64, tick: u64, direction: i32) {
        self.prepared = self
            .selected
            .get(&player)
            .copied()
            .filter(|source| matches!(source.action,Action::Move(d) if i32::from(d)==direction))
            .map(|source| MotionOrigin {
                request,
                tick,
                direction,
                source,
            });
    }
    pub fn decision_started(&mut self) {
        self.committed = None;
    }
    pub fn decision_succeeded(&mut self, commit: &Commit) {
        self.committed = self.prepared.filter(|origin| {
            origin.request == commit.request
                && origin.tick == commit.tick
                && origin.direction == commit.direction
                && origin.source.player == commit.player
        });
    }
    pub fn take_motion(&mut self, commit: &Commit) -> Option<CollectedInput> {
        self.committed
            .take()
            .filter(|origin| {
                origin.request == commit.request
                    && origin.tick == commit.tick
                    && origin.direction == commit.direction
                    && commit.direction != 0
            })
            .map(|origin| origin.source)
    }
}
