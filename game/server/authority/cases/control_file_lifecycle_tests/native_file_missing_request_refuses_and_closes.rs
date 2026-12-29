#[test]
fn native_file_missing_request_refuses_and_closes() -> io::Result<()> {
    run(
        "native_file_missing_request_refuses_and_closes",
        Case::Missing,
    )
}
