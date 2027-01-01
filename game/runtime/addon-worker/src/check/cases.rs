//! The frozen movement ABI v2 cases. Every word is written by hand from
//! `sdk/abi/abi.h` and the plan's field rules. Never compute one here.

use crate::{
    bindings::Record,
    guest::{Fault, Guest, Outcome},
};
use std::fmt;

// Signed words in two's complement.
const MINUS_1: u32 = 0xFFFF_FFFF;
const MINUS_2: u32 = 0xFFFF_FFFE;
const MINUS_320: u32 = 0xFFFF_FEC0;
const MINUS_9000: u32 = 0xFFFF_DCD8;
const MINUS_9001: u32 = 0xFFFF_DCD7;
const LOWEST: u32 = 0x8000_0000;
// Unsigned limits.
const LAST: u32 = 0xFFFF_FFFF;
const BEFORE_LAST: u32 = 0xFFFF_FFFE;

struct Accepted {
    id: &'static str,
    request: Record,
    reply: Record,
}

struct Refused {
    id: &'static str,
    request: Record,
    length: u32,
}

const fn accepted(id: &'static str, request: Record, reply: Record) -> Accepted {
    Accepted { id, request, reply }
}

const fn refused(id: &'static str, request: Record, length: u32) -> Refused {
    Refused {
        id,
        request,
        length,
    }
}

/// Request: bytes, version, owner, generation, sequence, caps, x, dx, contact,
/// steps, hits, reserved. Reply: the first six, dx, x, steps, hits, contact,
/// reserved.
#[rustfmt::skip]
const ACCEPTED: &[Accepted] = &[
    // One per permission mask, 0 to 7. An input outside the mask is zero.
    accepted("V1",  [48, 2, 7, 3, 100, 0, 0, 0, 0, 4, 1, 0],         [48, 2, 7, 3, 100, 0, 0, 0, 5, 1, 0, 0]),
    accepted("V2",  [48, 2, 7, 3, 101, 1, 0, MINUS_1, 0, 4, 1, 0],   [48, 2, 7, 3, 101, 1, MINUS_1, 0, 5, 1, 0, 0]),
    accepted("V3",  [48, 2, 7, 3, 102, 2, 750, 0, 0, 4, 1, 0],       [48, 2, 7, 3, 102, 2, 0, 750, 5, 1, 0, 0]),
    accepted("V4",  [48, 2, 7, 3, 103, 3, 750, MINUS_1, 0, 4, 1, 0], [48, 2, 7, 3, 103, 3, MINUS_1, 750, 5, 1, 0, 0]),
    accepted("V5",  [48, 2, 7, 3, 104, 4, 0, 0, 1, 4, 1, 0],         [48, 2, 7, 3, 104, 4, 0, 0, 5, 2, 1, 0]),
    accepted("V6",  [48, 2, 7, 3, 105, 5, 0, MINUS_1, 1, 4, 1, 0],   [48, 2, 7, 3, 105, 5, MINUS_1, 0, 5, 2, 1, 0]),
    accepted("V7",  [48, 2, 7, 3, 106, 6, 750, 0, 1, 4, 1, 0],       [48, 2, 7, 3, 106, 6, 0, 750, 5, 2, 1, 0]),
    accepted("V8",  [48, 2, 7, 3, 107, 7, 750, MINUS_1, 1, 4, 1, 0], [48, 2, 7, 3, 107, 7, MINUS_1, 750, 5, 2, 1, 0]),
    // The plan's own vector for mask 5.
    accepted("V9",  [48, 2, 7, 3, 11, 5, 0, MINUS_1, 1, 4, 1, 0],    [48, 2, 7, 3, 11, 5, MINUS_1, 0, 5, 2, 1, 0]),
    // The three cases the worker had before this list.
    accepted("V10", [48, 2, 17, 3, 41, 7, MINUS_320, MINUS_1, 1, 15, 2, 0], [48, 2, 17, 3, 41, 7, MINUS_1, MINUS_320, 16, 3, 1, 0]),
    accepted("V11", [48, 2, 17, 3, 42, 0, 0, 0, 0, 16, 3, 0],        [48, 2, 17, 3, 42, 0, 0, 0, 17, 3, 0, 0]),
    accepted("V12", [48, 2, 17, 3, 43, 3, 9000, 1, 0, 17, 3, 0],     [48, 2, 17, 3, 43, 3, 1, 9000, 18, 3, 0, 0]),
    // Bounds.
    accepted("V13", [48, 2, 7, 3, 110, 3, MINUS_9000, 1, 0, 4, 1, 0], [48, 2, 7, 3, 110, 3, 1, MINUS_9000, 5, 1, 0, 0]),
    accepted("V14", [48, 2, 7, 3, 111, 4, 0, 0, 1, 4, 4, 0],         [48, 2, 7, 3, 111, 4, 0, 0, 5, 5, 1, 0]),
    accepted("V15", [48, 2, 7, 3, 112, 4, 0, 0, 1, BEFORE_LAST, BEFORE_LAST, 0], [48, 2, 7, 3, 112, 4, 0, 0, LAST, LAST, 1, 0]),
    accepted("V16", [48, 2, LAST, LAST, LAST, 7, 9000, 1, 1, 0, 0, 0], [48, 2, LAST, LAST, LAST, 7, 1, 9000, 1, 1, 1, 0]),
];

#[rustfmt::skip]
const REFUSED: &[Refused] = &[
    // One word changed in a request that is valid otherwise.
    refused("R1",  [47, 2, 7, 3, 200, 7, 750, MINUS_1, 1, 15, 2, 0], 48),
    refused("R2",  [49, 2, 7, 3, 200, 7, 750, MINUS_1, 1, 15, 2, 0], 48),
    refused("R3",  [48, 1, 7, 3, 200, 7, 750, MINUS_1, 1, 15, 2, 0], 48),
    refused("R4",  [48, 3, 7, 3, 200, 7, 750, MINUS_1, 1, 15, 2, 0], 48),
    refused("R5",  [48, 2, 0, 3, 200, 7, 750, MINUS_1, 1, 15, 2, 0], 48),
    refused("R6",  [48, 2, 7, 0, 200, 7, 750, MINUS_1, 1, 15, 2, 0], 48),
    refused("R7",  [48, 2, 7, 3, 0, 7, 750, MINUS_1, 1, 15, 2, 0], 48),
    // Mask 8 grants no input, so this one starts from V1. Otherwise its inputs
    // would refuse it, not the unknown bit.
    refused("R8",  [48, 2, 7, 3, 100, 8, 0, 0, 0, 4, 1, 0], 48),
    refused("R9",  [48, 2, 7, 3, 200, 0x8000_0007, 750, MINUS_1, 1, 15, 2, 0], 48),
    refused("R10", [48, 2, 7, 3, 200, 7, 9001, MINUS_1, 1, 15, 2, 0], 48),
    refused("R11", [48, 2, 7, 3, 200, 7, MINUS_9001, MINUS_1, 1, 15, 2, 0], 48),
    refused("R12", [48, 2, 7, 3, 200, 7, LOWEST, MINUS_1, 1, 15, 2, 0], 48),
    refused("R13", [48, 2, 7, 3, 200, 7, 750, 2, 1, 15, 2, 0], 48),
    refused("R14", [48, 2, 7, 3, 200, 7, 750, MINUS_2, 1, 15, 2, 0], 48),
    refused("R15", [48, 2, 7, 3, 200, 7, 750, LOWEST, 1, 15, 2, 0], 48),
    refused("R16", [48, 2, 7, 3, 200, 7, 750, MINUS_1, 2, 15, 2, 0], 48),
    refused("R17", [48, 2, 7, 3, 200, 7, 750, MINUS_1, 1, LAST, 2, 0], 48),
    refused("R18", [48, 2, 7, 3, 200, 7, 750, MINUS_1, 1, 15, 16, 0], 48),
    refused("R19", [48, 2, 7, 3, 200, 7, 750, MINUS_1, 1, 15, 2, 1], 48),
    // V1 to V7 with one input outside the mask.
    refused("R20", [48, 2, 7, 3, 100, 0, 0, MINUS_1, 0, 4, 1, 0], 48),
    refused("R21", [48, 2, 7, 3, 100, 0, 750, 0, 0, 4, 1, 0], 48),
    refused("R22", [48, 2, 7, 3, 100, 0, 0, 0, 1, 4, 1, 0], 48),
    refused("R23", [48, 2, 7, 3, 101, 1, 750, MINUS_1, 0, 4, 1, 0], 48),
    refused("R24", [48, 2, 7, 3, 101, 1, 0, MINUS_1, 1, 4, 1, 0], 48),
    refused("R25", [48, 2, 7, 3, 102, 2, 750, MINUS_1, 0, 4, 1, 0], 48),
    refused("R26", [48, 2, 7, 3, 102, 2, 750, 0, 1, 4, 1, 0], 48),
    refused("R27", [48, 2, 7, 3, 103, 3, 750, MINUS_1, 1, 4, 1, 0], 48),
    refused("R28", [48, 2, 7, 3, 104, 4, 0, MINUS_1, 1, 4, 1, 0], 48),
    refused("R29", [48, 2, 7, 3, 104, 4, 750, 0, 1, 4, 1, 0], 48),
    refused("R30", [48, 2, 7, 3, 105, 5, 750, MINUS_1, 1, 4, 1, 0], 48),
    refused("R31", [48, 2, 7, 3, 106, 6, 750, MINUS_1, 1, 4, 1, 0], 48),
    // V8 with another call length.
    refused("R32", [48, 2, 7, 3, 107, 7, 750, MINUS_1, 1, 4, 1, 0], 0),
    refused("R33", [48, 2, 7, 3, 107, 7, 750, MINUS_1, 1, 4, 1, 0], 47),
    refused("R34", [48, 2, 7, 3, 107, 7, 750, MINUS_1, 1, 4, 1, 0], 49),
    refused("R35", [48, 2, 7, 3, 107, 7, 750, MINUS_1, 1, 4, 1, 0], LAST),
];

/// V8, sent again after every refusal.
#[rustfmt::skip]
const RECOVERY: Accepted =
    accepted("V8", [48, 2, 7, 3, 107, 7, 750, MINUS_1, 1, 4, 1, 0], [48, 2, 7, 3, 107, 7, MINUS_1, 750, 5, 2, 1, 0]);

/// Exchanges that gave the expected result.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub(crate) struct Counts {
    pub(crate) accepted: usize,
    pub(crate) refused: usize,
    pub(crate) recovered: usize,
}

const EXPECTED: Counts = Counts {
    accepted: 16,
    refused: 35,
    recovered: 35,
};

/// What one guest passed. `ids` holds each case once, in the order it ran.
pub(crate) struct Passed {
    pub(crate) counts: Counts,
    pub(crate) ids: Vec<&'static str>,
}

#[derive(Debug, PartialEq, Eq)]
pub(crate) enum Reason {
    WrongReply(Record),
    Accepted,
    Declined,
    Fault(Fault),
}

#[derive(Debug, PartialEq, Eq)]
pub(crate) enum Failure {
    Case { id: &'static str, reason: Reason },
    Recovery { after: &'static str, reason: Reason },
    Count(Counts),
}

impl fmt::Display for Reason {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::WrongReply(reply) => write!(f, "wrong reply {reply:?}"),
            Self::Accepted => f.write_str("invalid request accepted"),
            Self::Declined => f.write_str("valid request declined"),
            Self::Fault(fault) => write!(f, "exchange failed: {fault}"),
        }
    }
}

impl fmt::Display for Failure {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::Case { id, reason } => write!(f, "{id}: {reason}"),
            Self::Recovery { after, reason } => write!(f, "V8 after {after}: {reason}"),
            Self::Count(counts) => write!(f, "expected {EXPECTED:?}, ran {counts:?}"),
        }
    }
}

impl std::error::Error for Failure {}

fn accept(guest: Guest, case: &Accepted) -> Result<Guest, Reason> {
    match guest.exchange(&case.request, 48).map_err(Reason::Fault)? {
        (guest, Outcome::Reply(reply)) if reply == case.reply => Ok(guest),
        (_, Outcome::Reply(reply)) => Err(Reason::WrongReply(reply)),
        (_, Outcome::Declined) => Err(Reason::Declined),
    }
}

/// `exchange` has already compared the bytes of a declined request.
fn refuse(guest: Guest, case: &Refused) -> Result<Guest, Reason> {
    match guest
        .exchange(&case.request, case.length)
        .map_err(Reason::Fault)?
    {
        (guest, Outcome::Declined) => Ok(guest),
        (_, Outcome::Reply(_)) => Err(Reason::Accepted),
    }
}

/// Stops at the first failure. Fewer or more cases than expected also fail.
/// `observe` sees the guest after each exchange and the case it belonged to.
fn observed_suite<'a>(
    mut guest: Guest,
    accepted: impl IntoIterator<Item = &'a Accepted>,
    refused: impl IntoIterator<Item = &'a Refused>,
    mut observe: impl FnMut(&'static str, &Guest),
) -> Result<(Guest, Passed), Failure> {
    let mut counts = Counts::default();
    let mut ids = Vec::new();
    for case in accepted {
        let id = case.id;
        guest = accept(guest, case).map_err(|reason| Failure::Case { id, reason })?;
        observe(id, &guest);
        counts.accepted += 1;
        ids.push(id);
    }
    for case in refused {
        let id = case.id;
        guest = refuse(guest, case).map_err(|reason| Failure::Case { id, reason })?;
        observe(id, &guest);
        counts.refused += 1;
        guest =
            accept(guest, &RECOVERY).map_err(|reason| Failure::Recovery { after: id, reason })?;
        observe(RECOVERY.id, &guest);
        counts.recovered += 1;
        ids.push(id);
    }
    if counts == EXPECTED {
        Ok((guest, Passed { counts, ids }))
    } else {
        Err(Failure::Count(counts))
    }
}

/// All 86 exchanges on one guest.
pub(crate) fn run(guest: Guest) -> Result<(Guest, Passed), Failure> {
    run_observed(guest, |_, _| {})
}

/// The same exchanges, for a caller that reads the guest after each one.
pub(crate) fn run_observed(
    guest: Guest,
    observe: impl FnMut(&'static str, &Guest),
) -> Result<(Guest, Passed), Failure> {
    observed_suite(guest, ACCEPTED, REFUSED, observe)
}

#[cfg(test)]
pub(crate) mod tests {
    use super::super::faults::{DIRECT_FUNCTIONS, PAGE_MEMORY, compile, direct, open};
    use super::*;
    use crate::guest::{OpenError, Profile, Runtime};
    use std::io::{self, Read};
    use wasmtime::Trap;

    fn suite<'a>(
        guest: Guest,
        accepted: impl IntoIterator<Item = &'a Accepted>,
        refused: impl IntoIterator<Item = &'a Refused>,
    ) -> Result<(Guest, Passed), Failure> {
        observed_suite(guest, accepted, refused, |_, _| {})
    }

    /// Follows the header. Each rule is one line, so a test can break one.
    pub(crate) const CORRECT: &str = r#"(module
        (memory (export "memory") 1 1)
        (global $refusals (mut i32) (i32.const 0))
        (func (export "wreck_buffer") (result i32) (i32.const 1024))
        (func $refuse (result i32)
            (global.set $refusals (i32.add (global.get $refusals) (i32.const 1)))
            (i32.const 0))
        (func (export "wreck_exchange") (param $length i32) (result i32)
            (local $bytes i32) (local $version i32) (local $owner i32)
            (local $generation i32) (local $sequence i32) (local $caps i32)
            (local $x i32) (local $dx i32) (local $contact i32)
            (local $steps i32) (local $hits i32) (local $reserved i32)
            (local.set $bytes (i32.load (i32.const 1024)))
            (local.set $version (i32.load (i32.const 1028)))
            (local.set $owner (i32.load (i32.const 1032)))
            (local.set $generation (i32.load (i32.const 1036)))
            (local.set $sequence (i32.load (i32.const 1040)))
            (local.set $caps (i32.load (i32.const 1044)))
            (local.set $x (i32.load (i32.const 1048)))
            (local.set $dx (i32.load (i32.const 1052)))
            (local.set $contact (i32.load (i32.const 1056)))
            (local.set $steps (i32.load (i32.const 1060)))
            (local.set $hits (i32.load (i32.const 1064)))
            (local.set $reserved (i32.load (i32.const 1068)))
            (if (i32.ne (local.get $length) (i32.const 48)) (then (return (call $refuse))))
            (if (i32.ne (local.get $bytes) (i32.const 48)) (then (return (call $refuse))))
            (if (i32.ne (local.get $version) (i32.const 2)) (then (return (call $refuse))))
            (if (i32.eqz (local.get $owner)) (then (return (call $refuse))))
            (if (i32.eqz (local.get $generation)) (then (return (call $refuse))))
            (if (i32.eqz (local.get $sequence)) (then (return (call $refuse))))
            (if (i32.gt_u (local.get $caps) (i32.const 7)) (then (return (call $refuse))))
            (if (i32.gt_s (local.get $x) (i32.const 9000)) (then (return (call $refuse))))
            (if (i32.lt_s (local.get $x) (i32.const -9000)) (then (return (call $refuse))))
            (if (i32.gt_s (local.get $dx) (i32.const 1)) (then (return (call $refuse))))
            (if (i32.lt_s (local.get $dx) (i32.const -1)) (then (return (call $refuse))))
            (if (i32.gt_u (local.get $contact) (i32.const 1)) (then (return (call $refuse))))
            (if (i32.eq (local.get $steps) (i32.const -1)) (then (return (call $refuse))))
            (if (i32.gt_u (local.get $hits) (local.get $steps)) (then (return (call $refuse))))
            (if (i32.ne (local.get $reserved) (i32.const 0)) (then (return (call $refuse))))
            (if (i32.and (i32.ne (local.get $dx) (i32.const 0)) (i32.eqz (i32.and (local.get $caps) (i32.const 1)))) (then (return (call $refuse))))
            (if (i32.and (i32.ne (local.get $x) (i32.const 0)) (i32.eqz (i32.and (local.get $caps) (i32.const 2)))) (then (return (call $refuse))))
            (if (i32.and (i32.ne (local.get $contact) (i32.const 0)) (i32.eqz (i32.and (local.get $caps) (i32.const 4)))) (then (return (call $refuse))))
            (i32.store (i32.const 1048) (local.get $dx))
            (i32.store (i32.const 1052) (local.get $x))
            (i32.store (i32.const 1056) (i32.add (local.get $steps) (i32.const 1)))
            (i32.store (i32.const 1060) (i32.add (local.get $hits) (local.get $contact)))
            (i32.store (i32.const 1064) (local.get $contact))
            (;last;) (i32.const 48)))"#;

    const LENGTH: &str = "(i32.ne (local.get $length) (i32.const 48))";
    const BYTES: &str = "(i32.ne (local.get $bytes) (i32.const 48))";
    const VERSION: &str = "(i32.ne (local.get $version) (i32.const 2))";
    const OWNER: &str = "(i32.eqz (local.get $owner))";
    const GENERATION: &str = "(i32.eqz (local.get $generation))";
    const SEQUENCE: &str = "(i32.eqz (local.get $sequence))";
    const CAPS: &str = "(i32.gt_u (local.get $caps) (i32.const 7))";
    const X_HIGH: &str = "(i32.gt_s (local.get $x) (i32.const 9000))";
    const X_LOW: &str = "(i32.lt_s (local.get $x) (i32.const -9000))";
    const DX_HIGH: &str = "(i32.gt_s (local.get $dx) (i32.const 1))";
    const DX_LOW: &str = "(i32.lt_s (local.get $dx) (i32.const -1))";
    const CONTACT: &str = "(i32.gt_u (local.get $contact) (i32.const 1))";
    const STEPS: &str = "(i32.eq (local.get $steps) (i32.const -1))";
    const HITS: &str = "(i32.gt_u (local.get $hits) (local.get $steps))";
    const RESERVED: &str = "(i32.ne (local.get $reserved) (i32.const 0))";
    const MOVE_GRANT: &str = "(i32.and (i32.ne (local.get $dx) (i32.const 0)) (i32.eqz (i32.and (local.get $caps) (i32.const 1))))";
    const READ_GRANT: &str = "(i32.and (i32.ne (local.get $x) (i32.const 0)) (i32.eqz (i32.and (local.get $caps) (i32.const 2))))";
    const CONTACT_GRANT: &str = "(i32.and (i32.ne (local.get $contact) (i32.const 0)) (i32.eqz (i32.and (local.get $caps) (i32.const 4))))";
    const END: &str = "(;last;)";

    fn changed(from: &str, to: &str) -> String {
        assert_eq!(CORRECT.matches(from).count(), 1, "{from}");
        CORRECT.replace(from, to)
    }

    fn failure(runtime: &Runtime, wat: &str) -> Failure {
        match run(open(runtime, &compile(runtime, wat))) {
            Ok(_) => panic!("a broken guest passed"),
            Err(failure) => failure,
        }
    }

    fn find(id: &str) -> &'static Accepted {
        ACCEPTED.iter().find(|case| case.id == id).unwrap()
    }

    fn find_refused(id: &str) -> &'static Refused {
        REFUSED.iter().find(|case| case.id == id).unwrap()
    }

    /// The correct guest without these rules.
    fn without(rules: &[&str]) -> String {
        rules.iter().fold(CORRECT.to_owned(), |wat, rule| {
            assert_eq!(wat.matches(rule).count(), 1, "{rule}");
            wat.replace(rule, "(i32.const 0)")
        })
    }

    /// The correct guest refuses each case, and the broken one accepts it.
    fn refused_only_by_the_rule(runtime: &Runtime, ids: &[&str], broken: &str) {
        let correct = compile(runtime, CORRECT);
        let broken = compile(runtime, broken);
        for id in ids {
            let case = find_refused(id);
            assert_eq!(refuse(open(runtime, &correct), case).err(), None, "{id}");
            assert_eq!(
                refuse(open(runtime, &broken), case).err(),
                Some(Reason::Accepted),
                "{id}"
            );
        }
    }

    #[rustfmt::skip]
    const IDS: [&str; 51] = [
        "V1", "V2", "V3", "V4", "V5", "V6", "V7", "V8", "V9", "V10", "V11", "V12", "V13", "V14", "V15", "V16",
        "R1", "R2", "R3", "R4", "R5", "R6", "R7", "R8", "R9", "R10", "R11", "R12", "R13", "R14", "R15", "R16",
        "R17", "R18", "R19", "R20", "R21", "R22", "R23", "R24", "R25", "R26", "R27", "R28", "R29", "R30", "R31",
        "R32", "R33", "R34", "R35",
    ];

    include!("cases/cases/the_list_holds_every_case_once_and_in_order.rs");

    include!("cases/cases/a_correct_guest_passes_all_86_exchanges.rs");

    include!("cases/cases/records_have_the_exact_little_endian_bytes.rs");

    include!("cases/cases/each_refusal_is_one_word_away_from_an_accepted_request.rs");

    include!("cases/cases/each_refusal_catches_a_gap_that_no_other_case_catches.rs");

    include!("cases/cases/accepted_cases_catch_guests_that_refuse_too_much.rs");

    include!("cases/cases/every_word_of_the_reply_is_compared.rs");

    include!("cases/cases/n1_a_reply_in_request_order_fails.rs");

    include!("cases/cases/n2_a_reply_that_claims_every_action_fails_for_seven_masks.rs");

    include!("cases/cases/n3_a_step_counter_that_stands_still_fails.rs");

    include!("cases/cases/n4_a_guest_that_accepts_everything_fails.rs");

    include!("cases/cases/n5_a_guest_that_declines_everything_fails.rs");

    include!("cases/cases/n6_a_refusal_that_changes_one_byte_ends_the_guest.rs");

    include!("cases/cases/n7_a_wrong_return_length_ends_the_guest.rs");

    include!("cases/cases/n8_a_missing_or_repeated_case_fails_the_count.rs");

    include!("cases/cases/a_refusal_that_moves_private_state_fails_the_next_reply.rs");

    include!("cases/cases/a_fresh_guest_from_the_same_module_replaces_a_faulted_one.rs");

    include!("cases/cases/a1_each_mask_gets_its_own_reply.rs");

    include!("cases/cases/a2_an_input_without_its_grant_is_refused.rs");

    include!("cases/cases/a3_an_unknown_permission_bit_is_refused.rs");

    include!("cases/cases/b1_values_just_outside_a_field_are_refused.rs");

    include!("cases/cases/b2_a_refusal_leaves_every_byte_unchanged.rs");

    include!("cases/cases/b3_the_step_counter_never_wraps.rs");

    include!("cases/cases/b5_a_failed_case_discards_only_its_own_guest.rs");

    include!("cases/cases/b4_the_whole_exchange_buffer_must_fit.rs");

    include!("cases/cases/b6_module_input_stops_one_byte_past_64_mib.rs");
}
