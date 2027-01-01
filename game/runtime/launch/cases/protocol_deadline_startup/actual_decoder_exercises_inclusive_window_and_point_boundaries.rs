    #[test]
    fn actual_decoder_exercises_inclusive_window_and_point_boundaries() {
        for width in [3_u64,16] {for points in [1_u64,512] {let mut v=value();v["LastTick"]=json!(2762+width-1);v["MaxPoints"]=json!(points);assert!(decode(&v).is_ok());}}
        for (first,last) in [(0_u64,2),(2762,2761),(2762,2762),(2762,2763),(2762,2778),(u64::MAX-2,u64::MAX)] {let mut v=value();v["FirstTick"]=json!(first);v["LastTick"]=json!(last);assert!(decode(&v).is_err());}
        for points in [0_u64,513] {let mut v=value();v["MaxPoints"]=json!(points);assert!(decode(&v).is_err());}
    }
