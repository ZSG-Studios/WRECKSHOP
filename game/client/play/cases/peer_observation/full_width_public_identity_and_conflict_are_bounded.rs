{
    let mut s = OriginalOccurrence::default();
    assert_eq!(s.observe((u64::MAX, u64::MAX), true), Decision::First);
    assert_eq!(s.conflict(), Decision::Ambiguous);
    assert_eq!(s.conflict(), Decision::None);
    assert_eq!(s.observe((1, 1), true), Decision::None);
}
