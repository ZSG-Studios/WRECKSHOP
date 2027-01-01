#[test]
fn mixed_environment_names_refuse_case_variants() {
    use super::super::conflicting_name;
    assert!(!conflicting_name("PATH"));
    assert!(!conflicting_name("WRECKSHOP_PROTOCOL_DEADLINE_SELECTION"));
    assert!(entry_allowed(&args(), true, Some("{}"), false).is_ok());
    for field in ["WRECKSHOP_H11_SELECTION", "WRECKSHOP_CONTACT_DENIAL_SELECTION",
        "WRECKSHOP_ORDINARY_FULL_SELECTION", "WRECKSHOP_FRAME_CONTROL",
        "WRECKSHOP_LOCAL_QUALIFICATION", "WRECKSHOP_PHASE_TIMING", "WRECKSHOP_LIVE_UPDATE_TIMING"]
    {
        let mixed: String = field.chars().enumerate().map(|(index, value)| {
            if index % 2 == 0 { value.to_ascii_lowercase() } else { value.to_ascii_uppercase() }
        }).collect();
        for name in [field.to_string(), field.to_ascii_lowercase(), mixed] {
            assert!(conflicting_name(&name), "mixed family not recognized: {name}");
            assert!(entry_allowed(&args(), true, Some("{}"), conflicting_name(&name)).is_err());
        }
    }
}
