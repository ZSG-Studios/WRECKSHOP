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
fn suite<'a>(
    mut guest: Guest,
    accepted: impl IntoIterator<Item = &'a Accepted>,
    refused: impl IntoIterator<Item = &'a Refused>,
) -> Result<(Guest, Passed), Failure> {
    let mut counts = Counts::default();
    let mut ids = Vec::new();
    for case in accepted {
        let id = case.id;
        guest = accept(guest, case).map_err(|reason| Failure::Case { id, reason })?;
        counts.accepted += 1;
        ids.push(id);
    }
    for case in refused {
        let id = case.id;
        guest = refuse(guest, case).map_err(|reason| Failure::Case { id, reason })?;
        counts.refused += 1;
        guest =
            accept(guest, &RECOVERY).map_err(|reason| Failure::Recovery { after: id, reason })?;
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
    suite(guest, ACCEPTED, REFUSED)
}

#[cfg(test)]
pub(crate) mod tests {
    use super::super::faults::{DIRECT_FUNCTIONS, PAGE_MEMORY, compile, direct, open};
    use super::*;
    use crate::guest::{OpenError, Profile, Runtime};
    use std::io::{self, Read};
    use wasmtime::Trap;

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

    #[test]
    fn the_list_holds_every_case_once_and_in_order() {
        let accepted = ACCEPTED.iter().map(|case| case.id);
        let refused = REFUSED.iter().map(|case| case.id);
        assert!(accepted.chain(refused).eq(IDS));
        assert_eq!(find("V8").request, RECOVERY.request);
        assert_eq!(find("V8").reply, RECOVERY.reply);
    }

    #[test]
    fn a_correct_guest_passes_all_86_exchanges() {
        let runtime = Runtime::new().unwrap();
        let guest = open(&runtime, &compile(&runtime, CORRECT));
        let (_guest, passed) = run(guest).ok().unwrap();
        assert_eq!(passed.counts.accepted, 16);
        assert_eq!(passed.counts.refused, 35);
        assert_eq!(passed.counts.recovered, 35);
        assert_eq!(passed.ids, IDS);
    }

    /// The guest holds raw bytes and never decodes a word, so a host that reads
    /// and writes in the wrong order cannot agree with itself.
    #[test]
    fn records_have_the_exact_little_endian_bytes() {
        let rows = [
            (
                "V9",
                concat!(
                    r"\30\00\00\00\02\00\00\00\07\00\00\00\03\00\00\00\0b\00\00\00\05\00\00\00",
                    r"\00\00\00\00\ff\ff\ff\ff\01\00\00\00\04\00\00\00\01\00\00\00\00\00\00\00"
                ),
                concat!(
                    r"\30\00\00\00\02\00\00\00\07\00\00\00\03\00\00\00\0b\00\00\00\05\00\00\00",
                    r"\ff\ff\ff\ff\00\00\00\00\05\00\00\00\02\00\00\00\01\00\00\00\00\00\00\00"
                ),
            ),
            (
                "V10",
                concat!(
                    r"\30\00\00\00\02\00\00\00\11\00\00\00\03\00\00\00\29\00\00\00\07\00\00\00",
                    r"\c0\fe\ff\ff\ff\ff\ff\ff\01\00\00\00\0f\00\00\00\02\00\00\00\00\00\00\00"
                ),
                concat!(
                    r"\30\00\00\00\02\00\00\00\11\00\00\00\03\00\00\00\29\00\00\00\07\00\00\00",
                    r"\ff\ff\ff\ff\c0\fe\ff\ff\10\00\00\00\03\00\00\00\01\00\00\00\00\00\00\00"
                ),
            ),
            (
                "V12",
                concat!(
                    r"\30\00\00\00\02\00\00\00\11\00\00\00\03\00\00\00\2b\00\00\00\03\00\00\00",
                    r"\28\23\00\00\01\00\00\00\00\00\00\00\11\00\00\00\03\00\00\00\00\00\00\00"
                ),
                concat!(
                    r"\30\00\00\00\02\00\00\00\11\00\00\00\03\00\00\00\2b\00\00\00\03\00\00\00",
                    r"\01\00\00\00\28\23\00\00\12\00\00\00\03\00\00\00\00\00\00\00\00\00\00\00"
                ),
            ),
        ];
        let runtime = Runtime::new().unwrap();
        for (id, request, reply) in rows {
            let wat = format!(
                r#"(module
                (memory (export "memory") 1 1)
                (data (i32.const 2048) "{request}")
                (data (i32.const 3072) "{reply}")
                (func (export "wreck_buffer") (result i32) (i32.const 1024))
                (func (export "wreck_exchange") (param i32) (result i32)
                    (local $at i32)
                    (loop $next
                        (if (i32.ne
                                (i32.load8_u offset=1024 (local.get $at))
                                (i32.load8_u offset=2048 (local.get $at)))
                            (then (return (i32.const 0))))
                        (local.set $at (i32.add (local.get $at) (i32.const 1)))
                        (br_if $next (i32.lt_u (local.get $at) (i32.const 48))))
                    (memory.copy (i32.const 1024) (i32.const 3072) (i32.const 48))
                    (i32.const 48)))"#
            );
            let guest = open(&runtime, &compile(&runtime, &wat));
            assert_eq!(accept(guest, find(id)).err(), None, "{id}");
            // Control: the same guest declines any other request.
            let guest = open(&runtime, &compile(&runtime, &wat));
            assert_eq!(
                accept(guest, find("V16")).err(),
                Some(Reason::Declined),
                "{id}"
            );
        }
    }

    #[test]
    fn each_refusal_is_one_word_away_from_an_accepted_request() {
        // The base of R1 to R19 except R8. No accepted case holds it.
        #[rustfmt::skip]
        let base = accepted(
            "base",
            [48, 2, 7, 3, 200, 7, 750, MINUS_1, 1, 15, 2, 0],
            [48, 2, 7, 3, 200, 7, MINUS_1, 750, 16, 3, 1, 0],
        );
        let runtime = Runtime::new().unwrap();
        let guest = open(&runtime, &compile(&runtime, CORRECT));
        assert_eq!(accept(guest, &base).err(), None);

        #[rustfmt::skip]
        let twins = [
            "V1", "V1", "V1", "V2", "V2", "V3", "V3", "V4", "V5", "V5", "V6", "V7", "V8", "V8", "V8", "V8",
        ];
        assert_eq!(REFUSED.len(), 19 + twins.len());
        for (index, case) in REFUSED.iter().enumerate() {
            let twin = match index.checked_sub(19) {
                None if case.id == "R8" => find("V1"),
                None => &base,
                Some(index) => find(twins[index]),
            };
            let words = (0..12)
                .filter(|&word| case.request[word] != twin.request[word])
                .count();
            let differences = words + usize::from(case.length != 48);
            assert_eq!(differences, 1, "{}", case.id);
        }
    }

    /// For each refusal, a guest with one gap that no other case notices.
    #[test]
    fn each_refusal_catches_a_gap_that_no_other_case_catches() {
        #[rustfmt::skip]
        let gaps = [
            ("R1", BYTES, "(i32.lt_u (local.get $bytes) (i32.const 48))"),
            ("R2", BYTES, "(i32.gt_u (local.get $bytes) (i32.const 48))"),
            ("R3", VERSION, "(i32.lt_u (local.get $version) (i32.const 2))"),
            ("R4", VERSION, "(i32.gt_u (local.get $version) (i32.const 2))"),
            ("R5", OWNER, OWNER),
            ("R6", GENERATION, GENERATION),
            ("R7", SEQUENCE, SEQUENCE),
            ("R8", CAPS, "(i32.eq (local.get $caps) (i32.const 8))"),
            ("R9", CAPS, "(i32.lt_s (local.get $caps) (i32.const 0))"),
            ("R10", X_HIGH, X_HIGH),
            ("R11", X_LOW, "(i32.eq (local.get $x) (i32.const -9001))"),
            ("R12", X_LOW, "(i32.eq (local.get $x) (i32.const 0x80000000))"),
            ("R13", DX_HIGH, DX_HIGH),
            ("R14", DX_LOW, "(i32.eq (local.get $dx) (i32.const -2))"),
            ("R15", DX_LOW, "(i32.eq (local.get $dx) (i32.const 0x80000000))"),
            ("R16", CONTACT, CONTACT),
            ("R17", STEPS, STEPS),
            ("R18", HITS, HITS),
            ("R19", RESERVED, RESERVED),
            ("R20", MOVE_GRANT, "(i32.eq (local.get $caps) (i32.const 0))"),
            ("R21", READ_GRANT, "(i32.eq (local.get $caps) (i32.const 0))"),
            ("R22", CONTACT_GRANT, "(i32.eq (local.get $caps) (i32.const 0))"),
            ("R23", READ_GRANT, "(i32.eq (local.get $caps) (i32.const 1))"),
            ("R24", CONTACT_GRANT, "(i32.eq (local.get $caps) (i32.const 1))"),
            ("R25", MOVE_GRANT, "(i32.eq (local.get $caps) (i32.const 2))"),
            ("R26", CONTACT_GRANT, "(i32.eq (local.get $caps) (i32.const 2))"),
            ("R27", CONTACT_GRANT, "(i32.eq (local.get $caps) (i32.const 3))"),
            ("R28", MOVE_GRANT, "(i32.eq (local.get $caps) (i32.const 4))"),
            ("R29", READ_GRANT, "(i32.eq (local.get $caps) (i32.const 4))"),
            ("R30", READ_GRANT, "(i32.eq (local.get $caps) (i32.const 5))"),
            ("R31", MOVE_GRANT, "(i32.eq (local.get $caps) (i32.const 6))"),
            ("R32", LENGTH, "(i32.eqz (local.get $length))"),
            ("R33", LENGTH, "(i32.eq (local.get $length) (i32.const 47))"),
            ("R34", LENGTH, "(i32.eq (local.get $length) (i32.const 49))"),
            ("R35", LENGTH, "(i32.lt_s (local.get $length) (i32.const 0))"),
        ];
        assert!(gaps.iter().map(|gap| gap.0).eq(IDS[16..].iter().copied()));
        let runtime = Runtime::new().unwrap();
        for (id, rule, gap) in gaps {
            let wat = changed(rule, &format!("(i32.and {rule} (i32.eqz {gap}))"));
            let module = compile(&runtime, &wat);
            let reason = Reason::Accepted;
            assert_eq!(
                run(open(&runtime, &module)).err(),
                Some(Failure::Case { id, reason })
            );
            let others = REFUSED.iter().filter(|case| case.id != id);
            assert_eq!(
                suite(open(&runtime, &module), ACCEPTED, others).err(),
                Some(Failure::Count(Counts {
                    accepted: 16,
                    refused: 34,
                    recovered: 34
                })),
                "{id}"
            );
        }
    }

    /// V9 and V11 have no row. V9 differs from V6 only in its sequence, and V11
    /// stays because the worker already had it.
    #[test]
    fn accepted_cases_catch_guests_that_refuse_too_much() {
        #[rustfmt::skip]
        let extra = [
            ("V1", CAPS, "(i32.eq (local.get $caps) (i32.const 0))"),
            ("V2", CAPS, "(i32.eq (local.get $caps) (i32.const 1))"),
            ("V3", CAPS, "(i32.eq (local.get $caps) (i32.const 2))"),
            ("V4", CAPS, "(i32.eq (local.get $caps) (i32.const 3))"),
            ("V5", CAPS, "(i32.eq (local.get $caps) (i32.const 4))"),
            ("V6", CAPS, "(i32.eq (local.get $caps) (i32.const 5))"),
            ("V7", CAPS, "(i32.eq (local.get $caps) (i32.const 6))"),
            ("V8", CAPS, "(i32.eq (local.get $caps) (i32.const 7))"),
            ("V10", X_HIGH, "(i32.gt_u (local.get $x) (i32.const 9000))"),
            ("V12", X_HIGH, "(i32.ge_s (local.get $x) (i32.const 9000))"),
            ("V13", X_LOW, "(i32.le_s (local.get $x) (i32.const -9000))"),
            ("V14", HITS, "(i32.ge_u (local.get $hits) (local.get $steps))"),
            ("V15", STEPS, "(i32.ge_u (local.get $steps) (i32.const -2))"),
            ("V16", OWNER, "(i32.le_s (local.get $owner) (i32.const 0))"),
        ];
        let runtime = Runtime::new().unwrap();
        for (id, rule, wrong) in extra {
            let wat = changed(rule, &format!("(i32.or {rule} {wrong})"));
            let reason = Reason::Declined;
            assert_eq!(failure(&runtime, &wat), Failure::Case { id, reason });
        }
    }

    #[test]
    fn every_word_of_the_reply_is_compared() {
        let runtime = Runtime::new().unwrap();
        for word in 0..12 {
            let at = 1024 + 4 * word;
            let flip = format!(
                "(i32.store (i32.const {at}) (i32.xor (i32.load (i32.const {at})) (i32.const 1)))"
            );
            let mut reply = [48, 2, 7, 3, 100, 0, 0, 0, 5, 1, 0, 0];
            reply[word] ^= 1;
            let reason = Reason::WrongReply(reply);
            assert_eq!(
                failure(&runtime, &changed(END, &flip)),
                Failure::Case { id: "V1", reason }
            );
        }
    }

    #[test]
    fn n1_a_reply_in_request_order_fails() {
        let runtime = Runtime::new().unwrap();
        let undo = "(i32.store (i32.const 1048) (local.get $x))
            (i32.store (i32.const 1052) (local.get $dx))";
        let guest = open(&runtime, &compile(&runtime, &changed(END, undo)));
        assert_eq!(
            accept(guest, find("V8")).err(),
            Some(Reason::WrongReply([
                48, 2, 7, 3, 107, 7, 750, MINUS_1, 5, 2, 1, 0
            ]))
        );
    }

    #[test]
    fn n2_a_reply_that_claims_every_action_fails_for_seven_masks() {
        let runtime = Runtime::new().unwrap();
        let claim = "(i32.store (i32.const 1044) (i32.const 7))";
        let module = compile(&runtime, &changed(END, claim));
        for case in &ACCEPTED[..7] {
            let mut reply = case.reply;
            reply[5] = 7;
            assert_eq!(
                accept(open(&runtime, &module), case).err(),
                Some(Reason::WrongReply(reply)),
                "{}",
                case.id
            );
        }
        assert_eq!(accept(open(&runtime, &module), find("V8")).err(), None);
    }

    #[test]
    fn n3_a_step_counter_that_stands_still_fails() {
        let runtime = Runtime::new().unwrap();
        let wat = changed(
            "(i32.add (local.get $steps) (i32.const 1))",
            "(local.get $steps)",
        );
        let reason = Reason::WrongReply([48, 2, 7, 3, 100, 0, 0, 0, 4, 1, 0, 0]);
        assert_eq!(failure(&runtime, &wat), Failure::Case { id: "V1", reason });
    }

    #[test]
    fn n4_a_guest_that_accepts_everything_fails() {
        let runtime = Runtime::new().unwrap();
        let wat = CORRECT.replace("(then (return (call $refuse)))", "(then)");
        let reason = Reason::Accepted;
        assert_eq!(failure(&runtime, &wat), Failure::Case { id: "R1", reason });
    }

    #[test]
    fn n5_a_guest_that_declines_everything_fails() {
        let runtime = Runtime::new().unwrap();
        let wat = direct("", PAGE_MEMORY, DIRECT_FUNCTIONS);
        let reason = Reason::Declined;
        assert_eq!(failure(&runtime, &wat), Failure::Case { id: "V1", reason });
    }

    #[test]
    fn n6_a_refusal_that_changes_one_byte_ends_the_guest() {
        let runtime = Runtime::new().unwrap();
        for at in [1024, 1071, 1072, 1087] {
            let touch = format!(
                "(func $refuse (result i32)
                (i32.store8 (i32.const {at}) (i32.xor (i32.load8_u (i32.const {at})) (i32.const 1)))"
            );
            let reason = Reason::Fault(Fault::AlteredRequest);
            assert_eq!(
                failure(&runtime, &changed("(func $refuse (result i32)", &touch)),
                Failure::Case { id: "R1", reason },
                "{at}"
            );
            assert_eq!(runtime.live_guests(), 0);
        }
    }

    #[test]
    fn n7_a_wrong_return_length_ends_the_guest() {
        let runtime = Runtime::new().unwrap();
        for length in [47, 49] {
            let wat = changed(END, &format!("(return (i32.const {length}))"));
            let reason = Reason::Fault(Fault::BadLength(length));
            assert_eq!(failure(&runtime, &wat), Failure::Case { id: "V1", reason });
            assert_eq!(runtime.live_guests(), 0);
        }
    }

    #[test]
    fn n8_a_missing_or_repeated_case_fails_the_count() {
        let runtime = Runtime::new().unwrap();
        let module = compile(&runtime, CORRECT);
        let counted = |accepted: usize, refused: usize| {
            Some(Failure::Count(Counts {
                accepted,
                refused,
                recovered: refused,
            }))
        };
        let short = suite(open(&runtime, &module), &ACCEPTED[1..], REFUSED);
        assert_eq!(short.err(), counted(15, 35));
        let short = suite(open(&runtime, &module), ACCEPTED, &REFUSED[..34]);
        assert_eq!(short.err(), counted(16, 34));
        let long = ACCEPTED.iter().chain(&ACCEPTED[..1]);
        assert_eq!(
            suite(open(&runtime, &module), long, REFUSED).err(),
            counted(17, 35)
        );
    }

    #[test]
    fn a_refusal_that_moves_private_state_fails_the_next_reply() {
        let runtime = Runtime::new().unwrap();
        let wat = changed(
            "(i32.add (local.get $steps) (i32.const 1))",
            "(i32.add (i32.add (local.get $steps) (i32.const 1)) (global.get $refusals))",
        );
        let reason = Reason::WrongReply([48, 2, 7, 3, 107, 7, MINUS_1, 750, 6, 2, 1, 0]);
        assert_eq!(
            failure(&runtime, &wat),
            Failure::Recovery {
                after: "R1",
                reason
            }
        );
    }

    /// The guest traps on R7 with refusals already counted. Its replacement and
    /// its peer both do new work, and the count shows whose memory each one has.
    #[test]
    fn a_fresh_guest_from_the_same_module_replaces_a_faulted_one() {
        let runtime = Runtime::new().unwrap();
        let trap = format!(
            "{SEQUENCE} (then (unreachable)))
            (if (i32.eq (local.get $sequence) (i32.const 9)) (then
                (i32.store (i32.const 1024) (global.get $refusals))
                (return (i32.const 48))))
            (if {SEQUENCE}"
        );
        let module = compile(&runtime, &changed(SEQUENCE, &trap));
        // Replies with the refusal count in word 0.
        let count = |count| {
            accepted(
                "count",
                [48, 2, 7, 3, 9, 0, 0, 0, 0, 4, 1, 0],
                [count, 2, 7, 3, 9, 0, 0, 0, 0, 4, 1, 0],
            )
        };
        let peer = refuse(open(&runtime, &module), &REFUSED[0]).unwrap();
        let faulted = run(open(&runtime, &module)).err();
        let reason = Reason::Fault(Fault::Trap(Trap::UnreachableCodeReached));
        assert_eq!(faulted, Some(Failure::Case { id: "R7", reason }));
        assert_eq!(runtime.live_guests(), 1);

        let fresh = accept(open(&runtime, &module), &count(0)).unwrap();
        let fresh = accept(fresh, find("V8")).unwrap();
        let peer = accept(peer, &count(1)).unwrap();
        let peer = accept(peer, find("V8")).unwrap();
        assert_eq!(runtime.live_guests(), 2);
        drop((fresh, peer));
    }

    #[test]
    fn a1_each_mask_gets_its_own_reply() {
        let runtime = Runtime::new().unwrap();
        let correct = compile(&runtime, CORRECT);
        // The host sends zero for a position the guest may not read. A guest
        // that answers with the real one learned it elsewhere.
        let leak = "(i32.store (i32.const 1052) (i32.const 750))";
        let leaking = compile(&runtime, &changed(END, leak));
        for (mask, case) in (0..8).zip(ACCEPTED) {
            assert_eq!(case.request[5], mask);
            assert_eq!(accept(open(&runtime, &correct), case).err(), None);
            let hidden = (mask & 2 == 0).then(|| {
                let mut reply = case.reply;
                reply[7] = 750;
                Reason::WrongReply(reply)
            });
            assert_eq!(accept(open(&runtime, &leaking), case).err(), hidden);
        }
    }

    #[test]
    fn a2_an_input_without_its_grant_is_refused() {
        // Each refusal, and the accepted case where the same input is granted.
        #[rustfmt::skip]
        let granted = [
            ("R20", "V2"), ("R21", "V3"), ("R22", "V5"), ("R23", "V4"), ("R24", "V6"), ("R25", "V4"),
            ("R26", "V7"), ("R27", "V8"), ("R28", "V6"), ("R29", "V7"), ("R30", "V8"), ("R31", "V8"),
        ];
        for (refused, twin) in granted {
            let mut request = find_refused(refused).request;
            let twin = find(twin).request;
            assert_eq!((request[5] ^ twin[5]).count_ones(), 1, "{refused}");
            request[4] = twin[4];
            request[5] = twin[5];
            assert_eq!(request, twin, "{refused}");
        }
        let runtime = Runtime::new().unwrap();
        let broken = without(&[MOVE_GRANT, READ_GRANT, CONTACT_GRANT]);
        refused_only_by_the_rule(&runtime, &granted.map(|pair| pair.0), &broken);
    }

    #[test]
    fn a3_an_unknown_permission_bit_is_refused() {
        let runtime = Runtime::new().unwrap();
        refused_only_by_the_rule(&runtime, &["R8", "R9"], &without(&[CAPS]));
    }

    #[test]
    fn b1_values_just_outside_a_field_are_refused() {
        let runtime = Runtime::new().unwrap();
        let correct = compile(&runtime, CORRECT);
        // x 750, 9000 and -9000 with dx -1, 1 and 1.
        for id in ["V8", "V12", "V13"] {
            assert_eq!(accept(open(&runtime, &correct), find(id)).err(), None);
        }
        let broken = without(&[
            LENGTH, BYTES, VERSION, OWNER, GENERATION, SEQUENCE, X_HIGH, X_LOW, DX_HIGH, DX_LOW,
            CONTACT, RESERVED,
        ]);
        #[rustfmt::skip]
        let outside = [
            "R1", "R2", "R3", "R4", "R5", "R6", "R7", "R10", "R11", "R13", "R14", "R16", "R19",
            "R32", "R33", "R34", "R35",
        ];
        refused_only_by_the_rule(&runtime, &outside, &broken);
    }

    /// The host compares the bytes. This shows that it looks at all 64.
    #[test]
    fn b2_a_refusal_leaves_every_byte_unchanged() {
        let runtime = Runtime::new().unwrap();
        let correct = compile(&runtime, CORRECT);
        for case in REFUSED {
            assert_eq!(refuse(open(&runtime, &correct), case).err(), None);
        }
        for at in 1024..1088 {
            let touch = format!(
                "(func $refuse (result i32)
                (i32.store8 (i32.const {at}) (i32.xor (i32.load8_u (i32.const {at})) (i32.const 1)))"
            );
            let module = compile(&runtime, &changed("(func $refuse (result i32)", &touch));
            assert_eq!(
                refuse(open(&runtime, &module), find_refused("R3")).err(),
                Some(Reason::Fault(Fault::AlteredRequest)),
                "{at}"
            );
        }
    }

    #[test]
    fn b3_the_step_counter_never_wraps() {
        let runtime = Runtime::new().unwrap();
        let guest = open(&runtime, &compile(&runtime, CORRECT));
        let guest = accept(guest, find("V15")).unwrap();
        assert_eq!(refuse(guest, find_refused("R17")).err(), None);

        // Control: without the rule, the counter goes back to zero.
        let guest = open(&runtime, &compile(&runtime, &without(&[STEPS])));
        let wrapped = accepted(
            "wrapped",
            find_refused("R17").request,
            [48, 2, 7, 3, 200, 7, MINUS_1, 750, 0, 3, 1, 0],
        );
        assert_eq!(accept(guest, &wrapped).err(), None);
    }

    #[test]
    fn b5_a_failed_case_discards_only_its_own_guest() {
        let runtime = Runtime::new().unwrap();
        let mut peer = open(&runtime, &compile(&runtime, CORRECT));
        let touch = "(func $refuse (result i32) (i32.store8 (i32.const 1024) (i32.const 1))";
        for (wat, id) in [
            (changed(END, "(return (i32.const 47))"), "V1"),
            (changed(END, "(return (i32.const 49))"), "V1"),
            (
                changed(END, "(i32.store (i32.const 1068) (i32.const 1))"),
                "V1",
            ),
            (changed("(func $refuse (result i32)", touch), "R1"),
        ] {
            let failed = failure(&runtime, &wat);
            assert!(
                matches!(failed, Failure::Case { id: at, .. } if at == id),
                "{failed}"
            );
            assert_eq!(runtime.live_guests(), 1, "{failed}");
            peer = accept(peer, find("V8")).unwrap();
        }
    }

    #[test]
    fn b4_the_whole_exchange_buffer_must_fit() {
        let runtime = Runtime::new().unwrap();
        let refusal = |offset: u32| {
            let functions = format!(
                r#"(func (export "wreck_buffer") (result i32) (i32.const {offset}))
                (func (export "wreck_exchange") (param i32) (result i32) (i32.const 0))"#
            );
            let module = compile(&runtime, &direct("", PAGE_MEMORY, &functions));
            runtime.open(&module, Profile::Direct, &[]).err()
        };
        for offset in [0, 65473, u32::MAX] {
            assert_eq!(refusal(offset), Some(OpenError::InvalidBuffer), "{offset}");
        }
        for offset in [1, 65472] {
            assert_eq!(refusal(offset), None, "{offset}");
        }
    }

    #[test]
    fn b6_module_input_stops_one_byte_past_64_mib() {
        let read = |size| crate::read_limited(io::repeat(0).take(size), crate::MAX_INPUT_BYTES);
        assert_eq!(read(67_108_864).unwrap().len(), 67_108_864);
        let error = read(67_108_865).unwrap_err();
        assert_eq!(error.to_string(), "input exceeds size limit");
    }
}
