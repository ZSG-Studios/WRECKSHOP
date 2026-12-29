//! Windows-only inert lifecycle evidence for the unchanged native file adapter.
use super::*;
use std::{fs, os::windows::fs::MetadataExt, time::SystemTime};

// Reuse only the existing standard fresh-file backend, never credential provisioning.
#[path = "../../shared/networking/connection/files.rs"]
mod fixture_files;

const REQUEST_BYTES: &[u8] = b"inert lifecycle request sentinel";
const REPLY_BYTES: &[u8] = b"inert lifecycle reply sentinel";

fn ordinary_ancestors(path: &Path) -> io::Result<()> {
    if !path.is_absolute() {
        return Err(refused());
    }
    for part in path.ancestors() {
        let metadata = fs::symlink_metadata(part)?;
        if !metadata.is_dir()
            || metadata.file_type().is_symlink()
            || metadata.file_attributes() & 0x400 != 0
        {
            return Err(refused());
        }
    }
    Ok(())
}
fn fixture() -> io::Result<PathBuf> {
    let root = Path::new(env!("CARGO_MANIFEST_DIR"))
        .parent()
        .ok_or_else(refused)?;
    let parent = root.join(".data").join("tmp");
    ordinary_ancestors(&parent)?;
    let unique = SystemTime::now()
        .duration_since(SystemTime::UNIX_EPOCH)
        .map_err(|_| refused())?
        .as_nanos();
    let directory = parent.join(format!(
        "native-file-lifecycle-{}-{unique}",
        std::process::id()
    ));
    match fs::symlink_metadata(&directory) {
        Err(error) if error.kind() == io::ErrorKind::NotFound => (),
        _ => return Err(refused()),
    }
    // Original atomic protected creation, applied only to this new owned leaf.
    fixture_files::create_directory(&directory)?;
    ordinary_ancestors(&directory)?;
    Ok(directory)
}
fn terminal(client: &ControlFiles) -> io::Result<ExitStatus> {
    if !client.closed || client.writes.is_some() || !client.threads.is_empty() {
        return Err(refused());
    }
    if !matches!(client.replies.try_recv(), Err(TryRecvError::Disconnected)) {
        return Err(refused());
    }
    client
        .stop
        .child
        .lock()
        .map_err(|_| refused())?
        .try_wait()?
        .ok_or_else(refused)
}
#[derive(Clone, Copy)]
enum Case {
    Clean,
    Roundtrip,
    Missing,
    Abort,
}
fn run(id: &str, case: Case) -> io::Result<()> {
    let directory = fixture()?;
    if matches!(case, Case::Roundtrip) {
        fixture_files::write_new(&directory.join("control-1.request"), REQUEST_BYTES)?;
    }
    let mut client = ControlFiles::start(&directory)?;
    // Returning from actual start proves the exact Ready frame and initial idle check.
    let ready = client.bound_to(&directory) && client.idle().is_ok();
    let child_id = client.stop.child.lock().map_err(|_| refused())?.id();
    let operation = match case {
        Case::Clean => Ok(()),
        Case::Roundtrip => (|| {
            if client.read_request(1)? != REQUEST_BYTES {
                return Err(refused());
            }
            client.write_reply(1, REPLY_BYTES)?;
            if fixture_files::read(&directory.join("control-1.reply"))? != REPLY_BYTES {
                return Err(refused());
            }
            Ok(())
        })(),
        Case::Missing => {
            if client.read_request(1).is_err() {
                Ok(())
            } else {
                Err(refused())
            }
        }
        Case::Abort => client.stop_handle().abort(),
    };
    let clean = matches!(case, Case::Clean | Case::Roundtrip);
    let close = client.close();
    let observed_terminal = terminal(&client);
    let repeat = client.close();
    let same_child = client.stop.child.lock().map_err(|_| refused())?.id() == child_id;
    let failed_state_matches = client.failed != clean;
    let close_matches = close.is_ok() == clean && repeat.is_ok() == clean;
    let terminal_matches = observed_terminal
        .as_ref()
        .is_ok_and(|status| !clean || status.success());
    let fixture_preserved = ordinary_ancestors(&directory).is_ok();
    let exit_code = observed_terminal
        .as_ref()
        .ok()
        .and_then(|status| status.code())
        .map_or_else(|| "null".to_owned(), |code| code.to_string());
    let pass = fixture_preserved
        && ready
        && operation.is_ok()
        && failed_state_matches
        && close_matches
        && terminal_matches
        && same_child;
    // No paths, file contents, account data or process identifiers in public output.
    // On refused paths the adapter collapses individual join errors into failed;
    // drained handles establish completion, not independently successful joins.
    let join_success = if clean && close.is_ok() {
        "true"
    } else {
        "null"
    };
    println!(
        "native_file_lifecycle {{\"case\":\"{id}\",\"pass\":{pass},\"ready\":{ready},\"expectedClean\":{clean},\"operationMatched\":{},\"closeMatched\":{close_matches},\"childTerminal\":{terminal_matches},\"ioHandlesJoined\":{},\"ioJoinSuccess\":{join_success},\"repeatCloseMatched\":{},\"sameOwnedChild\":{same_child},\"fixturePreserved\":{fixture_preserved},\"exitCode\":{exit_code}}}",
        operation.is_ok(),
        client.closed && client.threads.is_empty(),
        repeat.is_ok() == clean,
    );
    if pass { Ok(()) } else { Err(refused()) }
}
#[test]
fn native_file_ready_closes_cleanly() -> io::Result<()> {
    run("native_file_ready_closes_cleanly", Case::Clean)
}
#[test]
fn native_file_roundtrip_closes_cleanly() -> io::Result<()> {
    run("native_file_roundtrip_closes_cleanly", Case::Roundtrip)
}
#[test]
fn native_file_missing_request_refuses_and_closes() -> io::Result<()> {
    run(
        "native_file_missing_request_refuses_and_closes",
        Case::Missing,
    )
}
#[test]
fn native_file_owned_abort_is_bounded_and_not_clean() -> io::Result<()> {
    run(
        "native_file_owned_abort_is_bounded_and_not_clean",
        Case::Abort,
    )
}
