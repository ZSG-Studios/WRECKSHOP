#[test]
fn w15_first_difference_names_the_line() {
    let lines = |text: &str| text.split(' ').map(String::from).collect::<Vec<_>>();
    assert_eq!(first_difference(&lines("a b c"), &lines("a b c")), None);
    assert_eq!(
        first_difference(&lines("a b c"), &lines("a x y")),
        Some(Difference {
            line: 2,
            expected: Some("b".into()),
            actual: Some("x".into())
        })
    );
    assert_eq!(
        first_difference(&lines("a b"), &lines("a")),
        Some(Difference {
            line: 2,
            expected: Some("b".into()),
            actual: None
        })
    );
}
