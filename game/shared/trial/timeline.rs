// Fixed Stage 1 five-action gameplay trial. Entries describe authored decisions;
// the application must observe the real source slots and scheduled releases.
#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub enum Leg {
    Impaired,
    Zero,
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
#[repr(u8)]
pub enum EventId {
    E0 = 0,
    E1 = 1,
    E2 = 2,
    E3 = 3,
    E4 = 4,
}

impl EventId {
    pub const fn source_offset(self) -> u8 {
        self as u8
    }

    pub const fn eligibility_offset(self) -> i8 {
        self.source_offset() as i8 - 4
    }

    pub const fn target_offset(self) -> u8 {
        self.source_offset() + 12
    }
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub enum Disposition {
    Retain,
    Drop,
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub struct SourceDecision {
    pub event: EventId,
    pub disposition: Disposition,
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
#[repr(u8)]
pub enum CopyKind {
    Original = 0,
    Copy = 1,
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub struct Release {
    /// Zero-based within this leg, including the order of same-tick releases.
    pub ordinal: u8,
    pub event: EventId,
    pub kind: CopyKind,
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub struct Tick {
    pub offset: u8,
    /// Evaluate this source slot before any releases on the same tick.
    pub source: Option<SourceDecision>,
    pub releases: &'static [Release],
}

const fn source_tick(
    event: EventId,
    disposition: Disposition,
    releases: &'static [Release],
) -> Tick {
    Tick {
        offset: event.source_offset(),
        source: Some(SourceDecision { event, disposition }),
        releases,
    }
}

const fn release_tick(offset: u8, releases: &'static [Release]) -> Tick {
    Tick {
        offset,
        source: None,
        releases,
    }
}

const fn release(ordinal: u8, event: EventId, kind: CopyKind) -> Release {
    Release {
        ordinal,
        event,
        kind,
    }
}

use CopyKind::Original;
use Disposition::{Drop, Retain};
use EventId::{E0, E1, E2, E3, E4};

const IMPAIRED: [Tick; 10] = [
    source_tick(E0, Retain, &[]),
    source_tick(E1, Retain, &[]),
    source_tick(E2, Drop, &[]),
    source_tick(E3, Retain, &[]),
    source_tick(E4, Retain, &[]),
    release_tick(5, &[release(0, E1, Original), release(1, E3, Original)]),
    release_tick(6, &[release(2, E1, CopyKind::Copy)]),
    release_tick(7, &[release(3, E0, Original)]),
    release_tick(8, &[release(4, E0, CopyKind::Copy)]),
    release_tick(13, &[release(5, E4, Original)]),
];

const ZERO: [Tick; 5] = [
    source_tick(E0, Retain, &[release(0, E0, Original)]),
    source_tick(E1, Retain, &[release(1, E1, Original)]),
    source_tick(E2, Retain, &[release(2, E2, Original)]),
    source_tick(E3, Retain, &[release(3, E3, Original)]),
    source_tick(E4, Retain, &[release(4, E4, Original)]),
];

/// Returns only the fixed meaningful ticks, in ascending host offset order.
pub const fn timeline(leg: Leg) -> &'static [Tick] {
    match leg {
        Leg::Impaired => &IMPAIRED,
        Leg::Zero => &ZERO,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn eligibility_and_targets_keep_the_original_coordinates() {
        let coordinates = [E0, E1, E2, E3, E4].map(|event| {
            (
                event.source_offset(),
                event.eligibility_offset(),
                event.target_offset(),
            )
        });
        assert_eq!(
            coordinates,
            [
                (0, -4, 12),
                (1, -3, 13),
                (2, -2, 14),
                (3, -1, 15),
                (4, 0, 16)
            ]
        );
    }

    #[test]
    fn impaired_timeline_keeps_the_drop_inversion_and_ordered_tie() {
        let ticks = timeline(Leg::Impaired);
        assert!(
            ticks
                .iter()
                .map(|tick| tick.offset)
                .eq([0, 1, 2, 3, 4, 5, 6, 7, 8, 13])
        );
        let decisions = ticks.iter().filter_map(|tick| {
            tick.source
                .map(|source| (tick.offset, source.event, source.disposition))
        });
        assert!(decisions.eq([
            (0, E0, Retain),
            (1, E1, Retain),
            (2, E2, Drop),
            (3, E3, Retain),
            (4, E4, Retain)
        ]));
        let releases = ticks.iter().flat_map(|tick| {
            tick.releases
                .iter()
                .map(move |row| (tick.offset, row.ordinal, row.event, row.kind))
        });
        assert!(releases.eq([
            (5, 0, E1, Original),
            (5, 1, E3, Original),
            (6, 2, E1, CopyKind::Copy),
            (7, 3, E0, Original),
            (8, 4, E0, CopyKind::Copy),
            (13, 5, E4, Original),
        ]));
    }

    #[test]
    fn zero_timeline_retains_and_releases_each_original_at_its_source_slot() {
        let ticks = timeline(Leg::Zero);
        assert_eq!(ticks.len(), 5);
        for (index, event) in [E0, E1, E2, E3, E4].into_iter().enumerate() {
            assert_eq!(ticks[index].offset, index as u8);
            assert_eq!(
                ticks[index].source,
                Some(SourceDecision {
                    event,
                    disposition: Retain,
                })
            );
            assert_eq!(
                ticks[index].releases,
                &[Release {
                    ordinal: index as u8,
                    event,
                    kind: Original,
                }]
            );
        }
    }
}
