#[test]
fn d6_tables_are_limited_in_number_and_size() {
    let runtime = Runtime::new().unwrap();
    let with = |tables: &str| direct("", PAGE_MEMORY, &format!("{tables} {DIRECT_FUNCTIONS}"));
    let refused_for = |tables: &str, reason: &str| {
        matches!(
            refusal(&runtime, &with(tables)),
            Some(OpenError::Call { name: "instantiate", fault: Fault::Host(message) })
                if message.contains(reason)
        )
    };
    let largest = "(table 65536 funcref) (table 65536 funcref)";
    assert_eq!(refusal(&runtime, &with(largest)), None);
    assert!(refused_for(
        "(table 1 funcref) (table 1 funcref) (table 1 funcref)",
        "table count too high"
    ));
    assert!(refused_for("(table 65537 funcref)", "exceeds table limits"));
}
