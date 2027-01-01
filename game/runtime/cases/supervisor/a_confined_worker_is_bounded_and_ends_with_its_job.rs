#[test]
fn a_confined_worker_is_bounded_and_ends_with_its_job() {
    use std::io::{Read, Write};
    use std::os::windows::process::CommandExt;

    const BOUNDED: i32 = 41;
    const ALLOCATED: i32 = 42;
    const STARTED_A_CHILD: i32 = 43;

    if std::env::var_os(HELD_CHILD).is_some() {
        // The byte arrives once the job holds this process.
        let _ = io::stdin().read_exact(&mut [0]);
        let mut memory = Vec::<u8>::new();
        if memory.try_reserve_exact(2 * job::WORKER_MEMORY).is_ok() {
            std::hint::black_box(&memory);
            std::process::exit(ALLOCATED);
        }
        let child = Command::new(std::env::current_exe().unwrap())
            .arg("--list")
            .stdin(Stdio::null())
            .stdout(Stdio::null())
            .stderr(Stdio::null())
            .creation_flags(0x0800_0000) // CREATE_NO_WINDOW
            .spawn();
        if let Ok(mut child) = child {
            let _ = child.wait();
            std::process::exit(STARTED_A_CHILD);
        }
        std::process::exit(BOUNDED);
    }

    let test = "a_confined_worker_is_bounded_and_ends_with_its_job";
    let (mut child, mut stdin, _stdout) = held_child(test);
    let job = confine(&mut child).unwrap();
    assert!(job.is_some());
    stdin.write_all(&[1]).unwrap();
    assert_eq!(child.wait().unwrap().code(), Some(BOUNDED));

    // This child is never told to go on, so only its job can end it.
    let (mut child, _stdin, _stdout) = held_child(test);
    let job = confine(&mut child).unwrap();
    assert!(job.is_some());
    assert!(child.try_wait().unwrap().is_none());
    drop(job);
    let until = Instant::now() + Duration::from_secs(30);
    while child.try_wait().unwrap().is_none() {
        assert!(Instant::now() < until, "the child outlived its job");
        thread::sleep(EXIT_POLL);
    }
}
