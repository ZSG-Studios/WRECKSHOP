#[test]
fn refused_launch_arguments_remove_credential_files() {
    use crate::shared::networking::connection::{ServerCredentials, private_process};

    let root = std::env::temp_dir().join(format!("wreckshop-dispatch-{}", std::process::id()));
    std::fs::create_dir_all(root.join(".data/tmp")).unwrap();
    let bind = "127.0.0.1:47103".parse().unwrap();
    let mut outcomes = Vec::new();
    for (label, prefix) in [
        ("direct", &[][..]),
        ("trial", &["--gameplay-fixture", "zero", "Host", "--"][..]),
    ] {
        let mut issuer = ServerCredentials::provision(&root, label, bind, false).unwrap();
        let directory = root.join(".data/tmp").join(format!("connect-{label}"));
        issuer.issue(1, &directory.join("client-0.token")).unwrap();
        private_process::operation(&directory.join("tickets.list"), "write", &1u64.to_le_bytes())
            .unwrap();
        let mut args: Vec<std::ffi::OsString> = prefix.iter().map(Into::into).collect();
        args.extend(["--host", "movement", "127.0.0.1:47103"].map(Into::into));
        args.push(directory.clone().into());

        let reported = crate::before_dispatch::<()>(&args, Err("refused".into()));
        let left: Vec<_> = ["server.bin", "client-0.token", "tickets.list"]
            .into_iter()
            .filter(|name| directory.join(name).exists())
            .collect();
        outcomes.push((reported, left));
    }
    std::fs::remove_dir_all(&root).unwrap();

    for (reported, left) in outcomes {
        assert_eq!(reported.unwrap_err(), "refused");
        assert_eq!(left, Vec::<&str>::new());
    }
}
