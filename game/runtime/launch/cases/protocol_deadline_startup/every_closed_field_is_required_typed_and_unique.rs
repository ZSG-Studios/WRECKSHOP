    #[test]
    fn every_closed_field_is_required_typed_and_unique() {
        let original=value();assert_eq!(original.as_object().expect("object").len(),FIELDS.len());assert!(decode(&original).is_ok());
        for key in FIELDS {
            let mut missing=original.clone();missing.as_object_mut().expect("object").remove(key);assert!(decode(&missing).is_err(),"missing {key}");
            for wrong in [Value::Bool(true),Value::Null] {let mut v=original.clone();v[key]=wrong;assert!(decode(&v).is_err(),"type/null {key}");}
            let text=serde_json::to_string(&original).expect("JSON");
            let duplicate=format!("{},\"{}\":{}}}",&text[..text.len()-1],key,original[key]);
            assert!(serde_json::from_str::<Value>(&duplicate).is_ok(),"duplicate stimulus must remain syntactically valid JSON: {key}");
            assert!(decode_wire(&duplicate,ids()).is_err(),"duplicate {key}");
        }
        for key in ["Unknown","HostPid","HostBirth","EnvelopeSession","OutputPath"] {let mut v=original.clone();v[key]=json!(1);assert!(decode(&v).is_err(),"unknown {key}");}
        assert!(decode_wire("[]",ids()).is_err());assert!(decode_wire("{",ids()).is_err());
    }
