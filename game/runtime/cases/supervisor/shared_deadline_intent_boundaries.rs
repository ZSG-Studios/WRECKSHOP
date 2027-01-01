#[test]
fn shared_deadline_intent_boundaries() {
    let _positive=DeadlineTrace::channel(DeadlineSelection {host_pid:42,host_birth:54,..intent()}).expect("valid native channel before refusals");
    for width in [3_u64,16] {for limit in [1_u64,512] {
        let selected=DeadlineSelection {last_tick:2762+width-1,limit,..intent()};
        assert!(selected.validate_intent().is_ok());
    }}
    for (first_tick,last_tick) in [(0_u64,2),(2762,2761),(2762,2762),(2762,2763),(2762,2778),(u64::MAX-2,u64::MAX)] {
        let selected=DeadlineSelection {first_tick,last_tick,..intent()};
        assert!(selected.validate_intent().is_err());
        assert!(DeadlineTrace::channel(DeadlineSelection {host_pid:42,host_birth:54,..selected}).is_err());
    }
    for limit in [0_u64,513] {
        let selected=DeadlineSelection {limit,..intent()};
        assert!(selected.validate_intent().is_err());
        assert!(DeadlineTrace::channel(DeadlineSelection {host_pid:42,host_birth:54,..selected}).is_err());
    }
}
