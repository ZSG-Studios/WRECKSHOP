// L194 inert rebind; original seed SHA256 5036C82D329348708744DE4A5FAF748B5B95EC810FC5AC066D6D1CD543C0F582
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
    fn a_dequeued_reply_must_pass_the_final_host_cutoff() {
        let origin = Instant::now();
        let at = |micros| origin + Duration::from_micros(micros);
        let deadline = at(2000);
        let request = Envelope {
            incarnation: 4, instance: 9, owner: 7, generation: 3,
            request: 1, session: 1, tick: 1,
        };
        let record: Record = [48, 2, 7, 3, 1, 7, 0, 0, 0, 0, 0, 0];
        let reply = Completion::Reply {
            envelope: request, record, elapsed: Duration::from_micros(100),
        };
        let sentinel = Envelope { request: 99, tick: 99, ..request };
        let mut observed = sentinel;
        assert!(matches!(
            finish_worker_poll(Some(reply), at(1999), deadline, &mut observed),
            Some(Outcome::Reply(actual)) if actual == record
        ));
        assert_eq!(observed, request);
        for final_check in [deadline, at(2001)] {
            observed = sentinel;
            assert!(matches!(
                finish_worker_poll(Some(reply), final_check, deadline, &mut observed),
                Some(Outcome::Expired)
            ));
            assert_eq!(observed, sentinel);
        }
    }
