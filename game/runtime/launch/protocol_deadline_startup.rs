//! PRIVATE PROPOSAL: unreachable until exact Lead producer and Engine joined review.
use std::ffi::{OsStr, OsString};
const FIELD: &str = "WRECKSHOP_PROTOCOL_DEADLINE_SELECTION";
pub(crate) fn conflicting_name(name: &str) -> bool {
    ["WRECKSHOP_H11_SELECTION", "WRECKSHOP_CONTACT_DENIAL_SELECTION",
     "WRECKSHOP_ORDINARY_FULL_SELECTION", "WRECKSHOP_FRAME_CONTROL",
     "WRECKSHOP_LOCAL_QUALIFICATION", "WRECKSHOP_PHASE_TIMING", "WRECKSHOP_LIVE_UPDATE_TIMING"]
        .iter().any(|field| name.eq_ignore_ascii_case(field))
}
fn conflicting() -> bool {
    std::env::vars_os().any(|(name, _)| name.to_str().is_some_and(conflicting_name))
}
pub(crate) fn entry_allowed(args:&[OsString],supported:bool,present:Option<&str>,conflicts:bool)->Result<(),String> {
    let Some(text)=present else {return Ok(());};
    if !supported {
        return Err("Protocol deadline startup unavailable in this build".into());
    }
    if text.is_empty() || text.len()>4096 || conflicts || args.len()!=4
        || args[0]!=OsStr::new("--host") || args[1]!=OsStr::new("movement")
        || args[2].is_empty() || args[3].is_empty() {
        return Err("Protocol deadline requires its sole ordinary Movement Host entry".into());
    }
    Ok(()) // Existing Launch::parse retains address and role-operand validation.
}
pub(crate) fn validate_entry(args:&[OsString])->Result<(),String> {
    let Some(raw)=std::env::var_os(FIELD) else {return Ok(());};
    let text=raw.to_str().ok_or("Protocol deadline selection is not UTF8")?;
    entry_allowed(args,cfg!(all(feature="server",target_os="windows",target_arch="x86_64",debug_assertions,
        not(any(feature="gameplay-trial",feature="test-incompatible-client")))),Some(text),conflicting())
}

#[cfg(all(feature="server",target_os="windows",target_arch="x86_64",debug_assertions,
    not(any(feature="gameplay-trial",feature="test-incompatible-client"))))]
pub(crate) mod eligible {
    use super::*;
    use crate::{runtime::{launch::ServerConfig,supervisor::DeadlineSelection},
        server::live::DeadlineCaptureAdmission,shared::diagnostics::{CaptureIdentity,Role}};
    use std::{fs,io::Read,path::{Component,Path,PathBuf},os::windows::fs::MetadataExt};
    use sha2::{Digest,Sha256};
    #[derive(serde::Deserialize)]
    #[serde(deny_unknown_fields,rename_all="PascalCase")]
    pub(crate) struct Wire {
        pub(crate) schema_version:u32,pub(crate) kind:String,pub(crate) mode:String,
        pub(crate) role:String,pub(crate) attempt:u32,pub(crate) stage_run:String,
        pub(crate) run:u64,pub(crate) session:u64,pub(crate) host_process:u64,
        pub(crate) first_tick:u64,pub(crate) last_tick:u64,pub(crate) max_points:u64,
        pub(crate) server_sha256:String,pub(crate) source_sha256:String,
        pub(crate) scenario_sha256:String,pub(crate) hook_sha256:String,
        pub(crate) review_sha256:String,pub(crate) pins_sha256:String,
    }
    #[derive(Clone,Copy)]
    pub(crate) struct LiveIds {pub(crate) run:u64,pub(crate) session:u64,pub(crate) host_process:u64}
    pub(crate) struct Context {pub(crate) stage_root:PathBuf,pub(crate) owned_root:PathBuf,pub(crate) host_trace:PathBuf}
    fn positive(value:u64)->bool { value>0 && value<=i64::MAX as u64 }
    fn live_id(name:&str)->Result<u64,String> {
        let raw=std::env::var(name).map_err(|_|"Protocol live ID unavailable")?;
        if raw.is_empty() || raw.starts_with('0') || !raw.bytes().all(|b|b.is_ascii_digit()) {
            return Err("Protocol live ID is not canonical".into());
        }
        raw.parse::<u64>().ok().filter(|v|positive(*v)).ok_or_else(||"Protocol live ID unavailable".into())
    }
    fn digest(raw:&str)->Result<[u8;32],String> {
        if raw.len()!=64 || !raw.bytes().all(|b|b.is_ascii_digit() || (b'A'..=b'F').contains(&b)) {
            return Err("Protocol digest malformed".into());
        }
        let mut value=[0;32];
        for (i,byte) in value.iter_mut().enumerate() {
            *byte=u8::from_str_radix(&raw[2*i..2*i+2],16).map_err(|_|"Protocol digest malformed")?;
        }
        if value==[0;32] { return Err("Protocol digest unavailable".into()); }
        Ok(value)
    }
    fn absolute(path:&Path)->Result<(),String> {
        if !path.is_absolute() || path.components().any(|p|matches!(p,Component::CurDir|Component::ParentDir)) {
            return Err("Protocol original absolute context required".into());
        }
        Ok(())
    }
    fn unlinked(path:&Path)->Result<(),String> {
        absolute(path)?;
        for ancestor in path.ancestors() {
            if fs::symlink_metadata(ancestor).map_err(|_|"Protocol context unavailable")?.file_attributes() & 0x400 != 0 {
                return Err("Protocol linked context refused".into());
            }
        }
        Ok(())
    }
    pub(crate) fn derive_context(session_dir:&Path,cwd:&Path,live_trace:&Path,host_quit:&Path,stage_run:&str)->Result<Context,String> {
        for path in [session_dir,cwd,live_trace,host_quit] {absolute(path)?;}
        if cwd.file_name()!=Some(OsStr::new("movement"))
            || cwd.parent().and_then(Path::file_name)!=Some(OsStr::new("stage")) {
            return Err("Protocol requires actual stage/movement context".into());
        }
        let root=cwd.parent().and_then(Path::parent).ok_or("Protocol stage missing")?;
        if root.file_name().and_then(OsStr::to_str)!=Some(stage_run) {
            return Err("Protocol actual stage run differs".into());
        }
        let mut ancestor=root;
        for name in ["multiplayer","movement","experiences","testing",".data"] {
            ancestor=ancestor.parent().ok_or("Protocol stage ancestry missing")?;
            if ancestor.file_name()!=Some(OsStr::new(name)) {return Err("Protocol stage ancestry differs".into());}
        }
        // connection.lua derives the provisioned path from this original only.
        let leaf=session_dir.file_name().and_then(OsStr::to_str).ok_or("Protocol provisioned session label missing")?;
        let suffix=leaf.strip_prefix("connect-live-").ok_or("Protocol provisioned session label differs")?;
        if suffix.len()!=32 || !suffix.bytes().all(|b|b.is_ascii_digit() || (b'a'..=b'f').contains(&b)) {
            return Err("Protocol provisioned session label differs".into());
        }
        let mut connection=session_dir;
        for name in ["tmp",".data","connection-work"] {
            connection=connection.parent().ok_or("Protocol provisioned session ancestry missing")?;
            if connection.file_name()!=Some(OsStr::new(name)) {return Err("Protocol provisioned session ancestry differs".into());}
        }
        let owned_root=connection.parent().ok_or("Protocol original launch root missing")?.to_path_buf();
        let host_trace=owned_root.join("Host.trace.jsonl");
        let expected_quit=session_dir.join("Host.quit");
        if live_trace!=host_trace.as_path() || host_quit!=expected_quit.as_path() {
            return Err("Protocol original launch trace or quit binding differs".into());
        }
        Ok(Context {stage_root:root.to_path_buf(),owned_root,host_trace})
    }
    pub(crate) fn match_image_digest(actual:[u8;32],expected:[u8;32])->Result<(),String> {
        if actual!=expected {return Err("Protocol selected server image differs".into());}
        Ok(())
    }
    fn match_image(path:&Path,expected:[u8;32])->Result<(),String> {
        unlinked(path)?;
        let mut file=fs::File::open(path).map_err(|_|"Protocol server image unavailable")?;
        let metadata=file.metadata().map_err(|_|"Protocol server image unavailable")?;
        if !metadata.is_file() || metadata.len()==0 || metadata.len()>536_870_912 {
            return Err("Protocol server image bound differs".into());
        }
        let mut hash=Sha256::new(); let mut buffer=[0;65536];
        loop {
            let n=file.read(&mut buffer).map_err(|_|"Protocol server image read failed")?;
            if n==0 {break;} hash.update(&buffer[..n]);
        }
        let actual:[u8;32]=hash.finalize().into();
        match_image_digest(actual,expected)
    }
    pub(crate) fn decode_wire(text:&str,actual:LiveIds)->Result<Wire,String> {
        if text.is_empty() || text.len()>4096 {return Err("Protocol deadline wire bound differs".into());}
        let wire:Wire=serde_json::from_str(text).map_err(|_|"Protocol closed deadline wire refused")?;
        if wire.schema_version!=1 || wire.kind!="SupervisedProtocolDeadlineCapture"
            || wire.mode!="Protocol" || wire.role!="Host" || wire.attempt!=1
            || wire.stage_run.is_empty() || wire.stage_run.len()>128
            || !wire.stage_run.bytes().all(|b|b.is_ascii_alphanumeric() || b==b'_' || b==b'-')
            || !positive(wire.host_process)
            || wire.run!=actual.run || wire.session!=actual.session || wire.host_process!=actual.host_process {
            return Err("Protocol original deadline scalar binding differs".into());
        }
        let intent=DeadlineSelection {run:wire.run,session:wire.session,host_pid:0,host_birth:0,
            first_tick:wire.first_tick,last_tick:wire.last_tick,limit:wire.max_points};
        intent.validate_intent().map_err(|_|"Protocol original deadline intent differs")?;
        for field in [&wire.server_sha256,&wire.source_sha256,&wire.scenario_sha256,&wire.hook_sha256,
            &wire.review_sha256,&wire.pins_sha256] {digest(field)?;}
        Ok(wire)
    }
    /// Proposed counterpart only: exact producer/setup pairing is an integration gate.
    pub(crate) fn take_host(config:&ServerConfig)->Result<Option<DeadlineCaptureAdmission>,String> {
        let Some(raw)=std::env::var_os(FIELD) else {return Ok(None);};
        let text=raw.to_str().ok_or("Protocol deadline operand is not UTF8")?;
        if conflicting() || config.experience!="movement" {return Err("Protocol deadline Host selection differs".into());}
        let wire=decode_wire(text,LiveIds {run:live_id("WRECKSHOP_LIVE_RUN_ID")?,
            session:live_id("WRECKSHOP_LIVE_SESSION_ID")?,host_process:live_id("WRECKSHOP_LIVE_PROCESS_ID")?})?;
        // These remaining digests are claims, NOT authenticated source proofs.
        let quit=PathBuf::from(std::env::var_os("WRECKSHOP_HOST_QUIT_FILE").ok_or("Protocol Host quit binding missing")?);
        let cwd=std::env::current_dir().map_err(|_|"Protocol staged cwd unavailable")?;
        let trace=PathBuf::from(std::env::var_os("WRECKSHOP_LIVE_TRACE").ok_or("Protocol Host trace missing")?);
        let context=derive_context(&config.session_dir,&cwd,&trace,&quit,&wire.stage_run)?;
        for path in [&cwd,&config.session_dir,&context.owned_root] {unlinked(path)?;}
        if context.host_trace.try_exists().map_err(|_|"Protocol trace freshness unavailable")? {
            return Err("Protocol original Host trace already exists".into());
        }
        let executable=std::env::current_exe().map_err(|_|"Protocol server image unavailable")?;
        match_image(&executable,digest(&wire.server_sha256)?)?;
        Ok(Some(DeadlineCaptureAdmission {
            capture:CaptureIdentity {run_id:wire.run,session_id:wire.session,
                process:wire.host_process,role:Role::Authority},
            selection:DeadlineSelection {run:wire.run,session:wire.session,host_pid:0,host_birth:0,
                first_tick:wire.first_tick,last_tick:wire.last_tick,limit:wire.max_points},
            owned_root:context.owned_root,host_trace:context.host_trace,
        }))
    }
    #[cfg(test)]
    mod typed_controls {
        use super::*;
        use super::super::entry_allowed;
        use serde_json::{json, Value};
        const FIELDS:[&str;18]=["SchemaVersion","Kind","Mode","Role","Attempt","StageRun","Run","Session","HostProcess","FirstTick","LastTick","MaxPoints","ServerSha256","SourceSha256","ScenarioSha256","HookSha256","ReviewSha256","PinsSha256"];
        const DIGESTS:[&str;6]=["ServerSha256","SourceSha256","ScenarioSha256","HookSha256","ReviewSha256","PinsSha256"];
        const STAGE:&str="2027-01-01_00-00-00-s1-protocol1";
        fn ids()->LiveIds {LiveIds {run:101,session:202,host_process:303}}
        fn args()->Vec<OsString> { ["--host","movement","127.0.0.1:24061","fixture-session"].into_iter().map(OsString::from).collect() }
        fn value()->Value {
            let mut v=json!({"SchemaVersion":1,"Kind":"SupervisedProtocolDeadlineCapture","Mode":"Protocol","Role":"Host","Attempt":1,"StageRun":STAGE,"Run":101,"Session":202,"HostProcess":303,"FirstTick":2762,"LastTick":2764,"MaxPoints":32});
            for key in DIGESTS {v[key]=Value::String("AA".repeat(32));} v
        }
        fn decode(v:&Value)->Result<Wire,String> {decode_wire(&serde_json::to_string(v).expect("fixture JSON"),ids())}
        include!("cases/protocol_deadline_startup/entry_absence_and_unsupported_or_mixed_shapes_use_actual_helper.rs");
        include!("cases/protocol_deadline_startup/every_closed_field_is_required_typed_and_unique.rs");
        include!("cases/protocol_deadline_startup/constants_and_distinct_live_identity_domains_are_bound.rs");
        include!("cases/protocol_deadline_startup/actual_decoder_exercises_inclusive_window_and_point_boundaries.rs");
        include!("cases/protocol_deadline_startup/digest_decoder_and_actual_image_comparator_refuse_mismatches.rs");
        include!("cases/protocol_deadline_startup/actual_context_helper_binds_stage_session_quit_and_original_trace.rs");
        include!("cases/protocol_deadline_startup/mixed_environment_names_refuse_case_variants.rs");
    }
}

#[cfg(all(feature="server",target_os="windows",target_arch="x86_64",debug_assertions,
    not(any(feature="gameplay-trial",feature="test-incompatible-client"))))]
pub(crate) use eligible::take_host;
