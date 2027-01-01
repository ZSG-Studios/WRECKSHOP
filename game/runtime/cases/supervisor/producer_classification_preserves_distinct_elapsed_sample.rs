// L194 inert rebind; original seed SHA256 15CD970C106481ABBEF3F5FF34D56A4DB84F1EE923B631B9E793426A7804D157
// Actual sealed source pair A10386B13C6C68BDB4D2BF85CBAC15E9E6AD5B1E14D997367404C720CC81F964.
// INERT, UNREGISTERED, UNCOMPILED proposal. Include inside supervisor.rs::tests.
// Base: composite supervisor 4810F4D3FE272CB970518E31D9C3BD02BB5075146F788685A5B734768E645546.
// Uses the existing held_request and finish_validated_reply_observed seam only.
// Does NOT exercise the emitted stage label, channel publication or default route.
#[test]
fn producer_classification_preserves_distinct_elapsed_sample() {
    let origin = Instant::now();
    let at = |micros: u64| origin + Duration::from_micros(micros);
    for (classified, elapsed_at, timely) in [
        (1999u64, 2001u64, true),
        (2000, 2001, false),
        (2001, 2002, false),
    ] {
        let request = Request {
            submitted: at(1500), deadline: at(2000), ..held_request()
        };
        let reads = std::cell::Cell::new(0usize);
        let clock = || {
            let read = reads.get();
            reads.set(read + 1);
            match read {
                0 => at(classified),
                1 => at(elapsed_at),
                _ => panic!("unexpected additional classification/elapsed clock read"),
            }
        };
        let (completion, observed) = request.finish_validated_reply_observed(
            HELD_ENVELOPE, HELD_RECORD, clock,
        );
        assert_eq!(reads.get(), 2);
        assert_eq!(observed, at(classified));
        let expected_elapsed = Duration::from_micros(elapsed_at - 1500);
        match completion {
            Completion::Reply { envelope, record, elapsed } if timely => {
                assert_eq!(envelope, HELD_ENVELOPE);
                assert_eq!(record, HELD_RECORD);
                assert_eq!(elapsed, expected_elapsed);
            }
            Completion::Expired { envelope, elapsed } if !timely => {
                assert_eq!(envelope, HELD_ENVELOPE);
                assert_eq!(elapsed, expected_elapsed);
            }
            other => panic!("classification changed across the elapsed read: {other:?}"),
        }
    }
}
