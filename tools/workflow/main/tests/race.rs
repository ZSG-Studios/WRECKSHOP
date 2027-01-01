mod support;
use std::process::Stdio;
use support::*;
#[test]
fn single_checkout_across_processes() {
    let f = Fixture::new();
    let a = f.key(ID);
    let b = f.key("WS-652");
    let mut runs = Vec::new();
    for i in 0..8 {
        let (who, id, key, path) = if i % 2 == 0 {
            (CLA, ID, &a, FILE)
        } else {
            (COD, "WS-652", &b, "Game/Fix.rs")
        };
        runs.push(
            f.command(who, &["checkout", id, key, path])
                .stdout(Stdio::piped())
                .stderr(Stdio::piped())
                .spawn()
                .unwrap(),
        );
    }
    let replies: Vec<_> = runs
        .into_iter()
        .map(|p| p.wait_with_output().unwrap())
        .collect();
    assert_eq!(replies.iter().filter(|r| r.status.success()).count(), 1);
    for output in replies.iter().filter(|o| !o.status.success()) {
        let e = String::from_utf8_lossy(&output.stderr);
        assert!(
            e.contains("Overlapping") || e.contains("already checked out"),
            "{e}"
        );
    }
    assert_eq!(
        f.ok(CLA, &["status"])["claims"].as_object().unwrap().len(),
        1
    );
}
