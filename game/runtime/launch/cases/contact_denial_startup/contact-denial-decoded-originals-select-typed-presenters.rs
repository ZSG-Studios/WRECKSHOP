#[test]
fn contact_denial_decoded_originals_select_typed_presenters() {
    use crate::client::play::presenter_order::OriginalClient;

    let decode_original_a = || decode(&wire("A", 13, 20, u64::MAX), 10, 11, 13).unwrap();
    let decode_original_b = || decode(&wire("B", 14, 20, 9), 10, 11, 14).unwrap();
    let a = presenter_selection(Some(decode_original_a()), true, std::process::id)
        .unwrap()
        .unwrap();
    let b = presenter_selection(Some(decode_original_b()), false, std::process::id)
        .unwrap()
        .unwrap();
    assert!(matches!(a.binding.role, OriginalClient::A));
    assert!(matches!(b.binding.role, OriginalClient::B));
    assert_eq!(a.binding.script_sha256, Some([0xab; 32]));
    assert_eq!(b.binding.script_sha256, None);
    for (selection, capture, scope) in [(a, 13, u64::MAX), (b, 14, 9)] {
        assert_eq!(selection.capture_host, 12);
        assert_eq!(selection.capture_process, capture);
        let binding = selection.binding;
        assert_eq!((binding.run, binding.session, binding.attempt), (10, 11, 1));
        assert_eq!(binding.windows_instance, scope);
        assert_eq!(binding.host_process, 20);
        assert_eq!(binding.client_process, std::process::id());
    }

    let role_error = Some("ContactDenial original client script role differs");
    assert_eq!(
        presenter_selection(Some(decode_original_a()), false, || panic!("unexpected PID read"))
            .err()
            .as_deref(),
        role_error
    );
    assert_eq!(
        presenter_selection(Some(decode_original_b()), true, || panic!("unexpected PID read"))
            .err()
            .as_deref(),
        role_error
    );
    assert!(
        presenter_selection(None, true, || panic!("unexpected PID read"))
            .unwrap()
            .is_none()
    );
}
