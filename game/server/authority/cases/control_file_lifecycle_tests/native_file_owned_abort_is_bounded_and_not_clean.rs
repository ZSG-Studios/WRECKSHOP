#[test]
fn native_file_owned_abort_is_bounded_and_not_clean() -> io::Result<()> {
    run(
        "native_file_owned_abort_is_bounded_and_not_clean",
        Case::Abort,
    )
}
