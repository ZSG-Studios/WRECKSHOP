    #[test]
    fn constants_and_distinct_live_identity_domains_are_bound() {
        let original=value();let wire=decode(&original).expect("typed wire");assert_eq!((wire.run,wire.session,wire.host_process),(101,202,303));
        for (key,wrong) in [("SchemaVersion",json!(2)),("Kind",json!("Other")),("Mode",json!("Full")),("Role",json!("A")),("Attempt",json!(2)),("StageRun",json!("")),("StageRun",json!("../other")),("StageRun",json!("x".repeat(129)))] {
            let mut v=original.clone();v[key]=wrong;assert!(decode(&v).is_err(),"constant {key}");
        }
        for key in ["Run","Session","HostProcess"] {for wrong in [0_u64,404,u64::MAX] {let mut v=original.clone();v[key]=json!(wrong);assert!(decode(&v).is_err(),"crossed {key}");}}
        assert!(decode_wire(&serde_json::to_string(&original).expect("JSON"),LiveIds {run:101,session:303,host_process:202}).is_err());
    }
