use super::windows::replace_snapshot;
use std::fs::{self, File};
use std::io::{self, Read};
use std::path::{Path, PathBuf};
use std::time::{SystemTime, UNIX_EPOCH};

struct CaptureDir(PathBuf);

impl CaptureDir {
    fn create() -> Self {
        let root = Path::new(env!("CARGO_MANIFEST_DIR")).ancestors().nth(5).unwrap();
        let parent = root.join(".data/testing/launch-native");
        fs::create_dir_all(&parent).unwrap();
        let stamp = SystemTime::now().duration_since(UNIX_EPOCH).unwrap().as_nanos();
        let dir = parent.join(format!("streams-{}-{stamp}", std::process::id()));
        fs::create_dir(&dir).unwrap();
        Self(dir)
    }
}

impl Drop for CaptureDir {
    fn drop(&mut self) {
        let result = fs::remove_dir_all(&self.0);
        if !std::thread::panicking() {
            result.unwrap();
        }
    }
}

include!("stream_publication_keeps_the_original_open_snapshot.rs");
include!("stream_publication_refuses_to_reuse_a_pending_file.rs");
