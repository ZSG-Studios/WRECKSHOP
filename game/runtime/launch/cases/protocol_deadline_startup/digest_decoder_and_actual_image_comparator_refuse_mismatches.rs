    #[test]
    fn digest_decoder_and_actual_image_comparator_refuse_mismatches() {
        assert!(decode(&value()).is_ok());
        for key in DIGESTS {for wrong in ["AA".repeat(31),"aa".repeat(32),"00".repeat(32),"GG".repeat(32)] {let mut v=value();v[key]=Value::String(wrong);assert!(decode(&v).is_err(),"digest {key}");}}
        assert!(match_image_digest([0xAA;32],[0xAA;32]).is_ok());assert!(match_image_digest([0xBB;32],[0xAA;32]).is_err());
    }
