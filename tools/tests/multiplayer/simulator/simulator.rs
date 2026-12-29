//! Deterministic scheduler for authored numeric fixture events and logical ticks.
use std::collections::BTreeSet;

pub type EventId = u16;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct ConfigV1 {
    pub seed: u32,
    pub latency_ticks: u32,
    pub jitter_ticks: u32,
    pub reorder_delay_ticks: u32,
    pub loss_per_10000: u32,
    pub duplicate_per_10000: u32,
    pub reorder_per_10000: u32,
}

pub const BASELINE: ConfigV1 = ConfigV1 {
    seed: 1,
    latency_ticks: 0,
    jitter_ticks: 0,
    reorder_delay_ticks: 0,
    loss_per_10000: 0,
    duplicate_per_10000: 0,
    reorder_per_10000: 0,
};

pub const SEEDED: ConfigV1 = ConfigV1 {
    seed: 1,
    latency_ticks: 2,
    jitter_ticks: 2,
    reorder_delay_ticks: 5,
    loss_per_10000: 6800,
    duplicate_per_10000: 5000,
    reorder_per_10000: 3000,
};

#[derive(Debug, PartialEq, Eq)]
pub enum Error {
    InvalidSeed,
    InvalidRate,
    InvalidDelay,
    DuplicateEventId,
}

#[derive(Debug, PartialEq, Eq)]
pub struct Decision {
    pub id: EventId,
    pub source_tick: u64,
    pub jitter: u32,
    pub duplicate_selected: bool,
    pub reorder_selected: bool,
    pub reorder_delay: u32,
    pub due: Option<u64>,
}

#[derive(Debug, PartialEq, Eq)]
pub struct Delivery {
    pub id: EventId,
    pub source_tick: u64,
    pub delivery_tick: u64,
    pub copy: u8,
}

#[derive(Debug, PartialEq, Eq)]
pub struct Schedule {
    pub decisions: Vec<Decision>,
    pub deliveries: Vec<Delivery>,
}

struct Draws(u64);

impl Draws {
    fn next(&mut self) -> u32 {
        self.0 = (self.0 * 48_271) % 2_147_483_647;
        self.0 as u32
    }
}

pub fn schedule(config: ConfigV1, ids: &[EventId]) -> Result<Schedule, Error> {
    if !(1..2_147_483_647).contains(&config.seed) {
        return Err(Error::InvalidSeed);
    }
    if [config.loss_per_10000, config.duplicate_per_10000, config.reorder_per_10000]
        .into_iter()
        .any(|rate| rate > 10_000)
    {
        return Err(Error::InvalidRate);
    }
    if [config.latency_ticks, config.jitter_ticks, config.reorder_delay_ticks]
        .into_iter()
        .any(|delay| delay > 1_000_000)
    {
        return Err(Error::InvalidDelay);
    }
    let mut unique = BTreeSet::new();
    if ids.iter().any(|id| !unique.insert(*id)) {
        return Err(Error::DuplicateEventId);
    }

    let mut draws = Draws(u64::from(config.seed));
    let mut decisions = Vec::with_capacity(ids.len());
    let mut deliveries = Vec::new();
    for (index, &id) in ids.iter().enumerate() {
        let source_tick = index as u64;
        // Always consume four draws per source event, including dropped events.
        let dropped = draws.next() % 10_000 < config.loss_per_10000;
        let jitter = draws.next() % (config.jitter_ticks + 1);
        let duplicate_selected = draws.next() % 10_000 < config.duplicate_per_10000;
        let reorder_selected = draws.next() % 10_000 < config.reorder_per_10000;
        let reorder_delay = if reorder_selected { config.reorder_delay_ticks } else { 0 };
        let delivery_tick = source_tick
            + u64::from(config.latency_ticks)
            + u64::from(jitter)
            + u64::from(reorder_delay);
        decisions.push(Decision {
            id, source_tick, jitter, duplicate_selected, reorder_selected, reorder_delay,
            due: (!dropped).then_some(delivery_tick),
        });
        if dropped {
            continue;
        }
        deliveries.push(Delivery { id, source_tick, delivery_tick, copy: 0 });
        if duplicate_selected {
            deliveries.push(Delivery { id, source_tick, delivery_tick: delivery_tick + 1, copy: 1 });
        }
    }

    deliveries.sort_unstable_by_key(|row| (row.delivery_tick, row.source_tick, row.copy));
    Ok(Schedule { decisions, deliveries })
}
