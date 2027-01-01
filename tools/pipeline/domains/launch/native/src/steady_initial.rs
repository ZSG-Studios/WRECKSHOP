//! Selected Windows original Start: custody checks before the existing child spawn.
use std::{env,io,path::Path};
pub use crate::steady_initial_protocol::Nomination;
fn agrees(key:&str,value:u64)->bool {env::var(key).is_ok_and(|v|v==value.to_string())}
pub fn selected(mode:&str,dir:&Path,argv:&[String])->io::Result<Option<Nomination>> {
    let Some(n)=Nomination::parse(mode).map_err(io::Error::other)? else {return Ok(None)};
    if dir.file_name().and_then(|s|s.to_str())!=Some(n.role_name())
        || argv.len()!=7 || !crate::platform::Tree::is_test_client(Path::new(&argv[0]),false)
        || argv[1]!="--join" || argv[2]!="movement" || argv[5]!="--script"
        || !Path::new(&argv[4]).is_absolute() || !Path::new(&argv[6]).is_absolute()
        || !agrees("WRECKSHOP_LIVE_RUN_ID",n.run)
        || !agrees("WRECKSHOP_LIVE_SESSION_ID",n.run)
        || !agrees("WRECKSHOP_LIVE_PROCESS_ID",n.capture())
        || !agrees("WRECKSHOP_CAPTURE_RUN_ID",n.run)
        || !agrees("WRECKSHOP_CAPTURE_SESSION_ID",n.run)
        || !agrees("WRECKSHOP_CAPTURE_PROCESS_ID",n.capture())
        || ["WRECKSHOP_LIVE_TRACE","WRECKSHOP_CLIENT_QUIT_FILE"].iter()
            .any(|k|env::var_os(k).is_none_or(|v|v.is_empty()))
        || ["WRECKSHOP_FRAME_CONTROL","WRECKSHOP_PAIRED_READY","WRECKSHOP_H11_SELECTION",
            "WRECKSHOP_ORDINARY_FULL_SELECTION","WRECKSHOP_CONTACT_DENIAL_SELECTION"].iter()
            .any(|k|env::var_os(k).is_some())
    {return Err(io::Error::other("Selected initial Steady original custody differs"));}
    Ok(Some(n))
}
#[cfg(test)]
mod tests {
    use super::*;
    include!("cases/ordinary_native_modes_do_not_consume_selected_metadata.rs");
}
#[cfg(test)]
#[path = "steady_initial_inherited_tests.rs"]
mod inherited_tests;
