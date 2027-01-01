//! Inert libtest controls. Only a separately released test may spawn this same
//! no-game libtest binary, using the production suspended/job/bootstrap route.
use super::*;
use std::{
    io::{self, Read},
    path::Path,
    time::{Duration, Instant},
};

const WAIT: Duration = Duration::from_secs(5);
#[repr(C)]
#[derive(Default)]
struct Ft {lo:u32,hi:u32}
#[link(name="kernel32")]
unsafe extern "system" {
    fn GetStdHandle(kind:u32)->*mut std::ffi::c_void;
    fn GetFileType(handle:*mut std::ffi::c_void)->u32;
    fn GetNamedPipeServerProcessId(handle:*mut std::ffi::c_void,pid:*mut u32)->i32;
    fn GetCurrentProcess()->*mut std::ffi::c_void;
    fn GetProcessTimes(handle:*mut std::ffi::c_void,c:*mut Ft,e:*mut Ft,k:*mut Ft,u:*mut Ft)->i32;
}
#[test]
#[ignore = "child entry only, invoked by the bounded production-transport controls"]
fn bootstrap_child() {
    let dir = std::env::current_dir().unwrap();
    crate::new_file(&dir.join("child-ready")).unwrap();
    let deadline = Instant::now() + WAIT;
    while !dir.join("job-observed").try_exists().unwrap() {
        assert!(Instant::now() < deadline, "parent did not observe the owned job");
        std::thread::sleep(Duration::from_millis(5));
    }
    let h=unsafe {GetStdHandle((-10_i32) as u32)};
    if unsafe {GetFileType(h)}!=3 {println!("bootstrap=default");return;}
    let mut raw=String::new();
    std::io::stdin().take((crate::steady_initial_protocol::LIMIT+1) as u64)
        .read_to_string(&mut raw).unwrap();
    let d = crate::steady_initial_protocol::Delivery::parse(&raw).unwrap_or_else(|reason| {
        let invalid = Nomination { run: 0, role: crate::steady_initial_protocol::Role::A };
        let prefix = format!("{}{}|", crate::steady_initial_protocol::MAGIC, invalid.mode());
        if raw.starts_with(&prefix) && reason == "Noncanonical initial Steady number" {
            eprintln!("bootstrap=refused run=0 role=A");
        }
        panic!("unexpected bootstrap delivery: {reason}");
    });
    let mut owner=0;
    assert_ne!(unsafe {GetNamedPipeServerProcessId(h,&mut owner)},0);
    let [mut c,mut e,mut k,mut u]=[Ft::default(),Ft::default(),Ft::default(),Ft::default()];
    assert_ne!(unsafe {GetProcessTimes(GetCurrentProcess(),&mut c,&mut e,&mut k,&mut u)},0);
    assert_eq!(d.pid,std::process::id());
    assert_eq!(d.created,(u64::from(c.hi)<<32)|u64::from(c.lo));
    assert_eq!(d.supervisor,owner);
    assert_ne!(owner,std::process::id());
    println!("bootstrap=selected role={}",d.nomination.role_name());
}

fn observe_job(
    tree: &mut crate::platform::Tree,
    dir: &Path,
    deadline: Instant,
) -> io::Result<crate::Census> {
    loop {
        if Instant::now() >= deadline || tree.poll()?.is_some() {
            return Err(io::Error::other("original child unavailable for owned job observation"));
        }
        if dir.join("child-ready").try_exists()? {
            return tree.census();
        }
        std::thread::sleep(Duration::from_millis(5));
    }
}

fn exercise(nomination:Option<Nomination>,expected:Option<&str>) {
    let package = std::path::Path::new(env!("CARGO_MANIFEST_DIR"));
    let root = package.ancestors().nth(5).expect("launch package checkout root");
    assert!(root.is_absolute()
        && root.join("tools/pipeline/domains/launch/native") == package
        && package.join("Cargo.toml").is_file(), "expected the reviewed launch package");
    let unique=std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).unwrap().as_nanos();
    let dir=root.join(format!(".data/tmp/si-{}-{unique}",std::process::id()));
    std::fs::create_dir_all(dir.parent().unwrap()).unwrap();
    std::fs::create_dir(&dir).unwrap();
    let (out,stdout)=std::io::pipe().unwrap();
    let (err,stderr)=std::io::pipe().unwrap();
    let drain=|mut reader:std::io::PipeReader|std::thread::spawn(move||{
        let mut bytes=Vec::new();reader.read_to_end(&mut bytes).map(|_|bytes)
    });
    let out=drain(out);let err=drain(err);
    let executable = std::env::current_exe().unwrap();
    let argv=vec![executable.to_str().unwrap().into(),
        "--ignored".into(),"--exact".into(),
        "steady_initial::inherited_tests::bootstrap_child".into(),"--nocapture".into()];
    let deadline=Instant::now()+WAIT;
    let start=match nomination {
        Some(n)=>crate::platform::Tree::start_steady(&argv,&dir,&dir,deadline,
            [stdout,stderr],std::process::id(),n,&"a".repeat(32)),
        None=>crate::platform::Tree::start(&argv,&dir,&dir,deadline,false,
            [stdout,stderr],std::process::id()),
    };
    let mut tree=start.unwrap();
    let observation = observe_job(&mut tree, &dir, deadline);
    let exit = (|| {
        if observation.is_err() {
            return Ok(None);
        }
        crate::new_file(&dir.join("job-observed"))?;
        while Instant::now() < deadline {
            if let Some(code) = tree.poll()? {
                return Ok(Some(code));
            }
            std::thread::sleep(Duration::from_millis(5));
        }
        Ok::<_, io::Error>(None)
    })();
    let observation_text = match &observation {
        Ok(row) => format!(
            "original_pid={}\nstarted={}\ncomplete={}\nremaining={:?}",
            tree.pid(), row.started, row.complete, row.remaining,
        ),
        Err(error) => format!("original_pid={}\nobservation_error={error:?}", tree.pid()),
    };
    // Stop the actual owned job on success, failure or timeout before asserting.
    let cleanup=tree.stop();
    drop(tree);
    let stdout=out.join().unwrap().unwrap();let stderr=err.join().unwrap().unwrap();
    std::fs::write(dir.join("stdout.log"),&stdout).unwrap();
    std::fs::write(dir.join("stderr.log"), &stderr).unwrap();
    std::fs::write(
        dir.join("result.txt"),
        format!("{observation_text}\nexit={exit:?}\njob_empty={cleanup:?}\n"),
    ).unwrap();
    let mut census = observation.unwrap();
    assert!(census.complete, "incomplete census of the original child's job");
    census.remaining.sort_unstable();
    let mut expected_members = [
        "conhost".to_owned(),
        executable.file_stem().unwrap().to_str().unwrap().to_lowercase(),
    ];
    expected_members.sort_unstable();
    assert_eq!(census.remaining, expected_members, "unexpected Windows job members");
    assert_eq!(census.started, expected_members.len(), "additional job process started");
    assert_eq!(cleanup.unwrap(), Some(census.started), "empty owned job with unchanged process total");
    let code = exit.unwrap();
    if let Some(marker)=expected {
        assert_eq!(code,Some(0));
        let marker = nomination.map_or_else(
            || marker.to_owned(),
            |selected| format!("{marker} role={}", selected.role_name()),
        );
        let output = std::str::from_utf8(&stdout).expect("child stdout");
        assert_eq!(output.lines().filter(|line| *line == marker.as_str()).count(), 1,
                   "expected one exact child bootstrap marker");
    } else {
        assert!(code.is_some_and(|c| c != 0), "invalid delivery must actually fail in child");
        let error = std::str::from_utf8(&stderr).expect("child diagnostics");
        assert_eq!(error.lines().filter(|s| *s == "bootstrap=refused run=0 role=A").count(), 1,
                   "child did not reject the expected zero-run nomination");
    }
}
include!("cases/inherited_selected_original_a_and_b_close_cleanly.rs");
include!("cases/inherited_default_remains_nul_and_closes_cleanly.rs");
include!("cases/inherited_invalid_nomination_refuses_and_closes_cleanly.rs");
