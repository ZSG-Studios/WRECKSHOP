// L194 inert rebind; original seed SHA256 4B0F085FF4C790A991DD8E7761FCDB684B7A72DFB585C35CCF8B4FFFB10BFAA6
// Actual sealed source pair A10386B13C6C68BDB4D2BF85CBAC15E9E6AD5B1E14D997367404C720CC81F964.
// INERT PRIVATE PROPOSAL: no include, registration, compile or execution.
// Rebound to SEALED L169 A10386B1; subsequent candidates require independent rebind.
// supervisor.rs SHA256 4810F4D3FE272CB970518E31D9C3BD02BB5075146F788685A5B734768E645546
// worker.rs SHA256 6D438199CEADD39AAEDC05DF675BAFC7F076419534CE3B90A86948661125E9D2
// fixture-aliases.proposed.json SHA256 2047D549DFF69397FF9DD60C37908C143168DB10CBAAFAF5E91C0C6566D9F0FA
// Existing authority no-late-commit proof is separate.
// NOT COVERED: installer/default sidecar output, disabled timing equivalence,
// signed/absent metadata, crossing between successive decision/elapsed samples,
// send/dequeue races, drop/partial footer or stalled-writer shutdown.
// No installer fixture, diagnostic hook or public selector is introduced.
// Adapted from L129 host-timing.rs.txt SHA256 B0451F8C263FD0CE09FB248E31881E03CAD7900EF25DCD4C57D883AE6ECB46E6
// Direct include inside worker.rs::timing_controls with use super::* supplied by owner.
#[test]
    fn preparation_consumes_the_original_absolute_budget() {
        let origin = Instant::now();
        let at = |micros| origin + Duration::from_micros(micros);
        let caller_deadline = origin + REPLY_BUDGET;
        assert_eq!(REPLY_BUDGET, Duration::from_millis(2));
        assert_eq!(call_deadline(at(1400), caller_deadline), Some(at(2000)));
        assert_eq!(
            call_deadline(at(1400), caller_deadline).unwrap() - at(1400),
            Duration::from_micros(600)
        );
        assert_eq!(call_deadline(at(1400), at(9000)), Some(at(3400)));
        assert_eq!(call_deadline(at(2000), caller_deadline), None);
        assert_eq!(call_deadline(at(2001), caller_deadline), None);
    }
