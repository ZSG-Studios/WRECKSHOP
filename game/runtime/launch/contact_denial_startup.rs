//! Explicit original supervised developer case metadata; values are claims.
//! Independent closed lifetime and original-source review remain mandatory.
use std::ffi::{OsStr, OsString};
const FIELD: &str = "WRECKSHOP_CONTACT_DENIAL_SELECTION";
const VECTOR: &str = "2C32DB2D3B2A470E2C0C2B80F50B1FE94730DC5F424DB4ECC7E69ADF902A6C10";
#[derive(PartialEq, Eq)]
enum Role {
    Host,
    A,
    B,
}
struct Supplied {
    schema: u32,
    kind: String,
    run_label: String,
    run: u64,
    session: u64,
    host: u64,
    capture: u64,
    role: Role,
    attempt: u32,
    scope_token: u64,
    host_pid: u32,
    vector_sha256: String,
    script_sha256: String,
}
fn digest(value: &str) -> Result<[u8; 32], String> {
    if value.len() != 64
        || !value
            .bytes()
            .all(|v| v.is_ascii_digit() || (b'A'..=b'F').contains(&v))
    {
        return Err("ContactDenial original script pin malformed".into());
    }
    let mut bytes = [0; 32];
    for (i, byte) in bytes.iter_mut().enumerate() {
        *byte = u8::from_str_radix(&value[i * 2..i * 2 + 2], 16)
            .map_err(|_| "ContactDenial script pin invalid")?;
    }
    if bytes == [0; 32] {
        return Err("ContactDenial script pin unavailable".into());
    }
    Ok(bytes)
}
fn decode(text: &str, run: u64, session: u64, capture: u64) -> Result<Supplied, String> {
    if text.is_empty() || text.len() > 2048 {
        return Err("ContactDenial selection bound differs".into());
    }
    let fields: Vec<_> = text.split('|').collect();
    if fields.len() != 13 {
        return Err("ContactDenial selection field count differs".into());
    }
    fn number(v: &str) -> Result<u64, String> {
        if v.is_empty()
            || !v.bytes().all(|b| b.is_ascii_digit())
            || (v.len() > 1 && v.starts_with('0'))
        {
            return Err("ContactDenial numeric field malformed".into());
        }
        v.parse()
            .map_err(|_| "ContactDenial numeric field overflow".into())
    }
    let data = Supplied {
        schema: u32::try_from(number(fields[0])?).map_err(|_| "ContactDenial schema overflow")?,
        kind: fields[1].into(),
        run_label: fields[2].into(),
        run: number(fields[3])?,
        session: number(fields[4])?,
        host: number(fields[5])?,
        capture: number(fields[6])?,
        role: match fields[7] {
            "Host" => Role::Host,
            "A" => Role::A,
            "B" => Role::B,
            _ => return Err("ContactDenial role differs".into()),
        },
        attempt: u32::try_from(number(fields[8])?).map_err(|_| "ContactDenial attempt overflow")?,
        scope_token: number(fields[9])?,
        host_pid: u32::try_from(number(fields[10])?)
            .map_err(|_| "ContactDenial Host PID overflow")?,
        vector_sha256: fields[11].into(),
        script_sha256: fields[12].into(),
    };
    if data.schema != 1
        || data.kind != "SupervisedContactDenial"
        || data.attempt != 1
        || data.vector_sha256 != VECTOR
        || data.scope_token == 0
        || data.run_label.is_empty()
        || data.run_label.len() > 128
        || !data
            .run_label
            .bytes()
            .all(|b| b.is_ascii_alphanumeric() || b == b'-' || b == b'_')
        || [data.run, data.session, data.host, data.capture]
            .iter()
            .any(|v| *v == 0 || *v > i64::MAX as u64)
        || data.run != run
        || data.session != session
        || data.capture != capture
        || (data.role == Role::Host && (data.host != capture || data.host_pid != 0))
        || (data.role != Role::Host && (data.host == capture || data.host_pid == 0))
    {
        return Err("ContactDenial original capture binding differs".into());
    }
    if data.role == Role::Host {
        if data.script_sha256 != "-" {
            return Err("Host script is unavailable before original anchor".into());
        }
    } else {
        digest(&data.script_sha256)?;
    }
    Ok(data)
}
fn capture(name: &str) -> Result<u64, String> {
    std::env::var(name)
        .ok()
        .and_then(|s| s.parse().ok())
        .filter(|v: &u64| *v > 0 && *v <= i64::MAX as u64)
        .ok_or_else(|| "ContactDenial original capture unavailable".into())
}
fn supplied() -> Result<Option<Supplied>, String> {
    let Some(raw) = std::env::var_os(FIELD) else {
        return Ok(None);
    };
    if std::env::var_os("WRECKSHOP_ORDINARY_FULL_SELECTION").is_some() {
        return Err("Conflicting original developer selections".into());
    }
    let data = decode(
        raw.to_str().ok_or("ContactDenial selection is not UTF8")?,
        capture("WRECKSHOP_LIVE_RUN_ID")?,
        capture("WRECKSHOP_LIVE_SESSION_ID")?,
        capture("WRECKSHOP_LIVE_PROCESS_ID")?,
    )?;
    if std::env::var_os("WRECKSHOP_LIVE_TRACE").is_none_or(|v| v.is_empty()) {
        return Err("ContactDenial supervised capture unavailable".into());
    }
    Ok(Some(data))
}
pub(crate) fn validate_entry(args: &[OsString]) -> Result<(), String> {
    if std::env::var_os(FIELD).is_some()
        && !matches!(args.first().map(OsString::as_os_str),Some(v) if v==OsStr::new("--host") || v==OsStr::new("--join"))
    {
        return Err("ContactDenial selection requires its original Host or Join".into());
    }
    Ok(())
}
#[cfg(feature = "server")]
pub(crate) struct ContactDenialHostSelection {
    source: Supplied,
}
#[cfg(feature = "server")]
pub(crate) fn take_host_selection(
    config: &super::ServerConfig,
) -> Result<Option<ContactDenialHostSelection>, String> {
    let Some(source) = supplied()? else {
        return Ok(None);
    };
    if source.role != Role::Host
        || config.experience != "movement"
        || std::env::var_os("WRECKSHOP_HOST_QUIT_FILE").is_none_or(|v| v.is_empty())
    {
        return Err("ContactDenial original Host selection differs".into());
    }
    Ok(Some(ContactDenialHostSelection { source }))
}
#[cfg(feature = "server")]
impl ContactDenialHostSelection {
    pub(crate) fn arm(self, world: &mut bevy::prelude::World) -> Result<(), String> {
        use crate::server::authority::{
            contact_denial_policy::{self, ContactDenialScope},
            contact_denial_slots::SlotObservationSelection,
        };
        // The consumed fixed13 source was matched once to this original Host.
        // Keep its scope in the selected resource; never reparse environment at
        // a physics tick or infer the case from player/arrival order.
        let source = self.source;
        contact_denial_policy::arm(
            world,
            ContactDenialScope { run: source.run, session: source.session, host: source.host },
            SlotObservationSelection::ContactDenial,
        )
        .map_err(|_| "ContactDenial original policy/slot setup unavailable".to_owned())
    }
}
#[cfg(feature = "client")]
pub(crate) fn take_presenter_selection(
    config: &super::ClientConfig,
) -> Result<Option<crate::client::D29PresenterSelection>, String> {
    let source = supplied()?;
    if let Some(original) = &source
        && (config.experience != "movement"
            || original.role == Role::Host
            || std::env::var_os("WRECKSHOP_CLIENT_QUIT_FILE").is_none_or(|v| v.is_empty())
            || original.run != capture("WRECKSHOP_CAPTURE_RUN_ID")?
            || original.session != capture("WRECKSHOP_CAPTURE_SESSION_ID")?
            || original.capture != capture("WRECKSHOP_CAPTURE_PROCESS_ID")?)
    {
        return Err("ContactDenial original client selection differs".into());
    }
    presenter_selection(source, config.script.is_some(), std::process::id)
}

#[cfg(feature = "client")]
fn presenter_selection(
    source: Option<Supplied>,
    has_script: bool,
    client_process: impl FnOnce() -> u32,
) -> Result<Option<crate::client::D29PresenterSelection>, String> {
    use crate::client::{
        D29PresenterSelection,
        play::presenter_order::{Binding, OriginalClient},
    };
    let Some(source) = source else {
        return Ok(None);
    };
    let (role, script_sha256) = match source.role {
        Role::A if has_script => (OriginalClient::A, Some(digest(&source.script_sha256)?)),
        Role::B if !has_script => (OriginalClient::B, None),
        _ => return Err("ContactDenial original client script role differs".into()),
    };
    Ok(Some(D29PresenterSelection {
        capture_host: source.host,
        capture_process: source.capture,
        binding: Binding {
            run: source.run,
            session: source.session,
            // Historical field name. Correlation claim ONLY, not a Windows identity proof.
            windows_instance: source.scope_token,
            host_process: source.host_pid,
            client_process: client_process(),
            role,
            attempt: 1,
            script_sha256,
        },
    }))
}
#[cfg(test)]
mod tests {
    use super::*;
    fn wire(role: &str, capture: u64, pid: u32, token: u64) -> String {
        format!(
            "1|SupervisedContactDenial|invented-run|10|11|12|{capture}|{role}|1|{token}|{pid}|{VECTOR}|{}",
            if role == "Host" {
                "-".to_owned()
            } else {
                "AB".repeat(32)
            }
        )
    }
    // Shared decoder assertions keep the client and server leaf selectors identical.
    fn assert_contact_denial_host_bound_to_allocated_capture() {
        assert!(decode(&wire("Host", 12, 0, 9), 10, 11, 12).is_ok());
        assert!(decode(&wire("Host", 13, 0, 9), 10, 11, 13).is_err());
    }

    fn assert_contact_denial_client_scope_is_full_width_correlation_only() {
        let d = decode(&wire("A", 13, 20, u64::MAX), 10, 11, 13).unwrap();
        assert_eq!(d.scope_token, u64::MAX);
        assert!(decode(&wire("B", 14, 20, 9), 10, 11, 14).is_ok());
    }

    fn assert_contact_denial_rejects_original_capture_mismatch() {
        assert!(decode(&wire("A", 13, 20, 9), 10, 11, 99).is_err());
        assert!(decode(&wire("A", 13, 20, 9), 99, 11, 13).is_err());
    }

    fn assert_contact_denial_rejects_extra_fields_and_unknown_role() {
        assert!(decode(&(wire("A", 13, 20, 9) + "|extra"), 10, 11, 13).is_err());
        assert!(decode(&wire("BClean", 13, 20, 9), 10, 11, 13).is_err());
    }

    fn assert_contact_denial_rejects_wrong_vector_and_missing_script() {
        assert!(
            decode(
                &wire("A", 13, 20, 9).replace(VECTOR, &"00".repeat(32)),
                10,
                11,
                13
            )
            .is_err()
        );
        assert!(
            decode(
                &wire("A", 13, 20, 9).replace(&"AB".repeat(32), &"00".repeat(32)),
                10,
                11,
                13
            )
            .is_err()
        );
    }

    fn assert_contact_denial_rejects_replacement_attempt_and_zero_scope() {
        assert!(decode(&wire("A", 13, 20, 9).replace("|A|1|", "|A|2|"), 10, 11, 13).is_err());
        assert!(decode(&wire("A", 13, 20, 0), 10, 11, 13).is_err());
    }

    #[cfg(any(feature = "client", not(feature = "server")))]
    include!("cases/contact_denial_startup/contact-denial-host-bound-to-allocated-capture.rs");
    #[cfg(all(feature = "server", not(feature = "client")))]
    include!("cases/contact_denial_startup/server-contact-denial-host-bound-to-allocated-capture.rs");
    #[cfg(any(feature = "client", not(feature = "server")))]
    include!("cases/contact_denial_startup/contact-denial-client-scope-is-full-width-correlation-only.rs");
    #[cfg(all(feature = "server", not(feature = "client")))]
    include!("cases/contact_denial_startup/server-contact-denial-client-scope-is-full-width-correlation-only.rs");
    #[cfg(any(feature = "client", not(feature = "server")))]
    include!("cases/contact_denial_startup/contact-denial-rejects-original-capture-mismatch.rs");
    #[cfg(all(feature = "server", not(feature = "client")))]
    include!("cases/contact_denial_startup/server-contact-denial-rejects-original-capture-mismatch.rs");
    #[cfg(any(feature = "client", not(feature = "server")))]
    include!("cases/contact_denial_startup/contact-denial-rejects-extra-fields-and-unknown-role.rs");
    #[cfg(all(feature = "server", not(feature = "client")))]
    include!("cases/contact_denial_startup/server-contact-denial-rejects-extra-fields-and-unknown-role.rs");
    #[cfg(any(feature = "client", not(feature = "server")))]
    include!("cases/contact_denial_startup/contact-denial-rejects-wrong-vector-and-missing-script.rs");
    #[cfg(all(feature = "server", not(feature = "client")))]
    include!("cases/contact_denial_startup/server-contact-denial-rejects-wrong-vector-and-missing-script.rs");
    #[cfg(any(feature = "client", not(feature = "server")))]
    include!("cases/contact_denial_startup/contact-denial-rejects-replacement-attempt-and-zero-scope.rs");
    #[cfg(all(feature = "server", not(feature = "client")))]
    include!("cases/contact_denial_startup/server-contact-denial-rejects-replacement-attempt-and-zero-scope.rs");
    #[cfg(feature = "client")]
    include!("cases/contact_denial_startup/contact-denial-decoded-originals-select-typed-presenters.rs");
}
