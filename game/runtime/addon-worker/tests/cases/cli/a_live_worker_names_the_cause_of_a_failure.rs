#[test]
fn a_live_worker_names_the_cause_of_a_failure() {
    use sha2::{Digest, Sha256};
    use std::io::Write;

    /// One frame of the live protocol: length, tag and fields.
    fn frame(tag: u8, fields: &[&[u8]]) -> Vec<u8> {
        let body = fields.concat();
        let length = u32::try_from(body.len() + 1).unwrap();
        [&length.to_le_bytes()[..], &[tag][..], &body[..]].concat()
    }

    let build = Sha256::digest(std::fs::read(WORKER).unwrap());
    let instance = 1u64.to_le_bytes();
    let module = b"not wasm";
    let mut input = frame(1, &[&1u32.to_le_bytes(), &build[..], &4u64.to_le_bytes()]);
    input.extend(frame(
        3,
        &[
            &instance,
            &Sha256::digest(module)[..],
            &(module.len() as u32).to_le_bytes(),
            &[1],
            &100_000u64.to_le_bytes(),
            &10u64.to_le_bytes(),
        ],
    ));
    input.extend(frame(4, &[&instance, module]));
    input.extend(frame(10, &[]));

    // A directory cannot be created as the trace file.
    let mut worker = Command::new(WORKER)
        .arg("--live")
        .env("WRECKSHOP_WORKER_LOG", env!("CARGO_TARGET_TMPDIR"))
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .spawn()
        .unwrap();
    worker.stdin.take().unwrap().write_all(&input).unwrap();
    let output = worker.wait_with_output().unwrap();
    let errors = String::from_utf8_lossy(&output.stderr);
    assert!(output.status.success(), "{errors}");
    // The last frame is the module fault. It carries no cause of its own.
    assert_eq!(output.stdout.last(), Some(&1), "{errors}");
    assert!(errors.contains("live worker: trace failed: "), "{errors}");
    assert!(
        errors.contains("live worker: module did not compile: "),
        "{errors}"
    );
}
