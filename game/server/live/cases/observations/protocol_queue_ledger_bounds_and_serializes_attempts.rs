#[test]
fn protocol_queue_ledger_bounds_and_serializes_attempts() {
    let mut ledger = ProtocolQueueLedger { rows: Vec::with_capacity(PROTOCOL_QUEUE_LIMIT), overflow: 0 };
    for index in 0..8u64 {
        let id = format!("issue-{index:032x}");
        let fact = super::AuthorityFact::protocol_refused(9_007_199_254_740_993 + index, &id, [1; 32], [2; 32]).unwrap();
        let super::AuthorityFact::ProtocolRefused(refusal) = fact else { panic!("actual refusal constructor"); };
        ledger.observe(u64::MAX - 7 + index, &refusal).unwrap().queued = index % 2 == 0;
    }
    let extra = super::AuthorityFact::protocol_refused(44, "issue-extra", [1; 32], [2; 32]).unwrap();
    let super::AuthorityFact::ProtocolRefused(extra) = extra else { unreachable!() };
    assert!(ledger.observe(9, &extra).is_none());
    assert_eq!(ledger.rows.len(), 8);
    assert_eq!(ledger.overflow, 1);
    let mut bytes = Vec::new();
    ledger.write_footer_member(&mut bytes).unwrap();
    assert!(bytes.starts_with(b",\"protocolQueue\":"));
    let mut object = b"{".to_vec();
    object.extend_from_slice(&bytes[1..]);
    object.push(b'}');
    let value: serde_json::Value = serde_json::from_slice(&object).unwrap();
    let queue = &value["protocolQueue"];
    assert_eq!(queue["schemaVersion"], 1);
    assert_eq!(queue["overflow"], "1");
    let rows = queue["rows"].as_array().unwrap();
    assert_eq!(rows.len(), 8);
    for (index, row) in rows.iter().enumerate() {
        assert_eq!(row["sequence"], (u64::MAX - 7 + index as u64).to_string());
        assert_eq!(row["tick"], (9_007_199_254_740_993u64 + index as u64).to_string());
        assert_eq!(row["evidenceId"], format!("issue-{index:032x}"));
        assert_eq!(row["outcome"], if index % 2 == 0 { "queued" } else { "dropped" });
    }
    ledger.overflow = u64::MAX;
    assert!(ledger.observe(10, &extra).is_none());
    assert_eq!(ledger.overflow, u64::MAX);
    for invalid in ["", "bad\"id", "bad\\id", "bad\nid", "bad id"] {
        assert!(super::AuthorityFact::protocol_refused(44, invalid, [1; 32], [2; 32]).is_none());
    }
}
