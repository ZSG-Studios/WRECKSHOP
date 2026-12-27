//! K1. A peer and a replacement continue from the host's counters after another
//! guest fails. The counters are the host's own copy from the last accepted
//! reply. The worker stores no checkpoint yet, so none is tested here.

use super::faults::{compile, open};
use crate::{
    bindings::Record,
    guest::{Fault, Guest, Outcome, Runtime},
};
use wasmtime::Trap;

/// Replies to one valid request with full grants, or traps on sequence 13.
/// `steps` says where the guest takes its step counter from.
fn guest(steps: &str) -> String {
    format!(
        r#"(module
        (memory (export "memory") 1 1)
        (global $own (mut i32) (i32.const 4))
        (func (export "wreck_buffer") (result i32) (i32.const 1024))
        (func (export "wreck_exchange") (param i32) (result i32)
            (local $x i32) (local $contact i32) (local $hits i32)
            (if (i32.eq (i32.load (i32.const 1040)) (i32.const 13)) (then (unreachable)))
            (local.set $x (i32.load (i32.const 1048)))
            (local.set $contact (i32.load (i32.const 1056)))
            (local.set $hits (i32.load (i32.const 1064)))
            (i32.store (i32.const 1048) (i32.load (i32.const 1052)))
            (i32.store (i32.const 1052) (local.get $x))
            (global.set $own (i32.add (global.get $own) (i32.const 1)))
            (i32.store (i32.const 1056) {steps})
            (i32.store (i32.const 1060) (i32.add (local.get $hits) (local.get $contact)))
            (i32.store (i32.const 1064) (local.get $contact))
            (i32.const 48)))"#
    )
}

/// Follows the header: the counter comes from the request.
const FROM_REQUEST: &str = "(i32.add (i32.load (i32.const 1060)) (i32.const 1))";
/// Breaks it: the counter lives in the guest and dies with it.
const FROM_ITSELF: &str = "(global.get $own)";

const MINUS_1: u32 = 0xFFFF_FFFF;

/// The host's copy of what one guest last had accepted.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
struct Checkpoint {
    steps: u32,
    hits: u32,
}

/// Sends one request from the checkpoint and returns the raw reply.
fn send(guest: Guest, generation: u32, sequence: u32, from: Checkpoint) -> (Guest, Record) {
    let Checkpoint { steps, hits } = from;
    let request = [
        48, 2, 7, generation, sequence, 7, 750, MINUS_1, 1, steps, hits, 0,
    ];
    match guest.exchange(&request, 48).unwrap() {
        (guest, Outcome::Reply(reply)) => (guest, reply),
        (_, Outcome::Declined) => panic!("a valid request was declined"),
    }
}

/// How the other guest ended, then the peer's replies before that, after it,
/// and from its replacement.
fn replies(steps: &str) -> (Option<Fault>, [Record; 3]) {
    let runtime = Runtime::new().unwrap();
    let module = compile(&runtime, &guest(steps));
    let saved = |reply: &Record| Checkpoint {
        steps: reply[8],
        hits: reply[9],
    };

    let start = Checkpoint { steps: 4, hits: 1 };
    let (peer, before) = send(open(&runtime, &module), 3, 11, start);
    let checkpoint = saved(&before);

    let failing = open(&runtime, &module);
    let request = [48, 2, 8, 3, 13, 7, 750, MINUS_1, 1, 90, 80, 0];
    let fault = failing.exchange(&request, 48).err();
    assert_eq!(runtime.live_guests(), 1);

    let (peer, after) = send(peer, 3, 12, checkpoint);
    let checkpoint = saved(&after);
    drop(peer);
    assert_eq!(runtime.live_guests(), 0);

    // Its generation is higher, so the old guest's replies stay recognizable.
    let (_replacement, rebuilt) = send(open(&runtime, &module), 4, 1, checkpoint);
    (fault, [before, after, rebuilt])
}

const TRAPPED: Option<Fault> = Some(Fault::Trap(Trap::UnreachableCodeReached));

#[test]
fn k1_a_peer_and_a_replacement_continue_after_another_guest_fails() {
    assert_eq!(
        replies(FROM_REQUEST),
        (
            TRAPPED,
            [
                [48, 2, 7, 3, 11, 7, MINUS_1, 750, 5, 2, 1, 0],
                [48, 2, 7, 3, 12, 7, MINUS_1, 750, 6, 3, 1, 0],
                [48, 2, 7, 4, 1, 7, MINUS_1, 750, 7, 4, 1, 0],
            ]
        )
    );
}

/// Control: a guest that keeps its own counter looks right until it is rebuilt.
/// Then it starts again at 5 although the checkpoint says 6.
#[test]
fn k1_control_a_counter_kept_in_the_guest_is_lost_on_rebuild() {
    assert_eq!(
        replies(FROM_ITSELF),
        (
            TRAPPED,
            [
                [48, 2, 7, 3, 11, 7, MINUS_1, 750, 5, 2, 1, 0],
                [48, 2, 7, 3, 12, 7, MINUS_1, 750, 6, 3, 1, 0],
                [48, 2, 7, 4, 1, 7, MINUS_1, 750, 5, 4, 1, 0],
            ]
        )
    );
}
