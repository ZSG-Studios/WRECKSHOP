    #[test]
    fn entry_absence_and_unsupported_or_mixed_shapes_use_actual_helper() {
        assert!(entry_allowed(&[],false,None,true).is_ok());
        assert!(entry_allowed(&args(),true,None,false).is_ok());
        assert!(entry_allowed(&args(),true,Some("{}"),false).is_ok());
        assert!(entry_allowed(&args(),false,Some("{}"),false).is_err());
        assert!(entry_allowed(&args(),true,Some("{}"),true).is_err());
        assert!(entry_allowed(&args(),true,Some(""),false).is_err());
        assert!(entry_allowed(&args(),true,Some(&"x".repeat(4097)),false).is_err());
        for (index,text) in [(0,"--join"),(1,"other"),(2,""),(3,"")] {
            let mut a=args();a[index]=OsString::from(text);assert!(entry_allowed(&a,true,Some("{}"),false).is_err());
        }
        let mut profiles=args();profiles.extend([OsString::from("--requested-profiles"),OsString::from("profiles.json")]);
        assert!(entry_allowed(&profiles,true,Some("{}"),false).is_err());
        let mut wrapped=args();wrapped.insert(0,OsString::from("--gameplay-fixture"));
        assert!(entry_allowed(&wrapped,true,Some("{}"),false).is_err());
    }
