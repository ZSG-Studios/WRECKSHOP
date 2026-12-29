#[test]
fn refuses_an_oversized_module() {
    refused(&vec![0; LINKED_LIMIT], 1, "reaches");
}
