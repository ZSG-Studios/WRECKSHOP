use super::hold::{serve, Held};
use std::fs::{self, OpenOptions};
use std::io;
use std::path::PathBuf;
use std::sync::mpsc;
use std::time::Duration;

struct Folder(PathBuf);

impl Folder {
    fn new(name: &str) -> Self {
        let dir = std::env::temp_dir().join(format!("wreckshop-hold-{}-{name}", std::process::id()));
        fs::create_dir(&dir).unwrap();
        Self(dir)
    }
}

impl Drop for Folder {
    fn drop(&mut self) {
        let _ = fs::remove_dir_all(&self.0);
    }
}

include!("hold_refuses_writes_while_held.rs");
include!("hold_refuses_inputs_it_cannot_own.rs");
include!("hold_reports_an_added_input.rs");
include!("hold_releases_when_its_launcher_is_gone.rs");
include!("hold_keeps_a_running_image_startable.rs");
