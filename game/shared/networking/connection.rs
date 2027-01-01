//! Development-only credentials. Never expose provisioning through the guest ABI.
mod files;
pub(crate) mod private_process;
use lightyear::netcode::{ConnectToken, Key, USER_DATA_BYTES, try_generate_key};
use std::{
    collections::{HashMap, HashSet},
    io,
    net::SocketAddr,
    path::{Path, PathBuf},
};
pub const PROTOCOL_ID: u64 = 0x5752_4543_4b53_3031;
pub const TOKEN_SECONDS: i32 = 60;
pub const CONNECTION_TIMEOUT_SECONDS: i32 = 10;
const LIMIT: usize = 4096;
#[cfg(feature = "server")]
const SESSION_TICKETS: u64 = 64;
fn invalid() -> io::Error {
    io::Error::other("development connection rejected")
}
fn random_id() -> io::Result<u64> {
    let mut bytes = try_generate_key().map_err(|_| invalid())?;
    let id = u64::from_le_bytes(bytes[..8].try_into().map_err(|_| invalid())?);
    bytes.fill(0);
    if id == 0 {
        return Err(invalid());
    }
    Ok(id)
}
/// Write a new credential file. A failed write removes only the partial file it
/// created. An earlier file or unexpected contents stay in place.
#[cfg(feature = "server")]
fn write_credential(path: &Path, bytes: &[u8]) -> io::Result<()> {
    write_credential_with(path, bytes, files::write_new)
}
/// `write` is a parameter so a case can cut a write short.
#[cfg(feature = "server")]
fn write_credential_with(
    path: &Path,
    bytes: &[u8],
    write: impl FnOnce(&Path, &[u8]) -> io::Result<()>,
) -> io::Result<()> {
    let absent = matches!(
        std::fs::symlink_metadata(path),
        Err(error) if error.kind() == io::ErrorKind::NotFound
    );
    let Err(error) = write(path, bytes) else {
        return Ok(());
    };
    if absent && files::read(path).is_ok_and(|partial| bytes.starts_with(&partial)) {
        let _ = files::remove(path);
    }
    Err(error)
}
/// Opaque server material; deliberately no Debug or serialization implementation.
#[cfg(feature = "server")]
pub struct ServerCredentials {
    key: Key,
    endpoint: SocketAddr,
    /// The session directory. Every ticket belongs directly inside it.
    directory: PathBuf,
    owned: Vec<(PathBuf, Vec<u8>)>,
    issued: HashSet<u64>,
}
#[cfg(feature = "server")]
impl ServerCredentials {
    /// Native server CLI only. A fresh directory is mandatory; no overwrite/reuse.
    pub fn provision(
        root: &Path,
        label: &str,
        endpoint: SocketAddr,
        allow_lan: bool,
    ) -> io::Result<Self> {
        if label.is_empty()
            || label.len() > 40
            || !label
                .bytes()
                .all(|c| c.is_ascii_lowercase() || c.is_ascii_digit() || c == b'-')
            || endpoint.port() == 0
            || endpoint.ip().is_unspecified()
            || endpoint.ip().is_multicast()
            || (!endpoint.ip().is_loopback() && !allow_lan)
        {
            return Err(invalid());
        }
        let directory = root.join(".data/tmp").join(format!("connect-{label}"));
        files::create_directory(&directory)?;
        let key = try_generate_key().map_err(|_| invalid())?;
        if key.iter().all(|b| *b == 0) {
            return Err(invalid());
        }
        let mut bytes = PROTOCOL_ID.to_le_bytes().to_vec();
        bytes.extend_from_slice(&key);
        bytes.extend_from_slice(endpoint.to_string().as_bytes());
        let path = directory.join("server.bin");
        write_credential(&path, &bytes)?;
        Ok(Self {
            key,
            endpoint,
            directory,
            owned: vec![(path, bytes)],
            issued: HashSet::new(),
        })
    }
    pub fn load(path: &Path) -> io::Result<Self> {
        let mut bytes = files::read(path)?;
        if bytes.len() <= 40 || bytes[..8] != PROTOCOL_ID.to_le_bytes() {
            return Err(invalid());
        }
        let key: Key = bytes[8..40].try_into().map_err(|_| invalid())?;
        let endpoint: SocketAddr = std::str::from_utf8(&bytes[40..])
            .map_err(|_| invalid())?
            .parse()
            .map_err(|_| invalid())?;
        if key.iter().all(|b| *b == 0) || endpoint.port() == 0 || endpoint.ip().is_unspecified() {
            return Err(invalid());
        }
        let directory = path.parent().ok_or_else(invalid)?.to_path_buf();
        let retained = bytes.clone();
        bytes.fill(0);
        Ok(Self {
            key,
            endpoint,
            directory,
            owned: vec![(path.to_path_buf(), retained)],
            issued: HashSet::new(),
        })
    }
    /// A path directly inside the session directory. Cleaned credentials hold none.
    fn holds(&self, path: &Path) -> bool {
        !self.owned.is_empty() && path.parent() == Some(self.directory.as_path())
    }
    /// Adopt only an explicitly known ticket after loading an existing server file.
    /// Startup/launcher must supply its original ticket list; never sweep the directory.
    pub fn track_ticket(&mut self, path: &Path) -> io::Result<()> {
        if self.owned.len() >= LIMIT
            || !self.holds(path)
            || self.owned.iter().any(|(known, _)| known == path)
        {
            return Err(invalid());
        }
        let bytes = files::read(path)?;
        let split = bytes.iter().position(|b| *b == b'\n').ok_or_else(invalid)?;
        if bytes.len() - split - 1 != 2048
            || std::str::from_utf8(&bytes[..split]).map_err(|_| invalid())?
                != self.endpoint.to_string()
        {
            return Err(invalid());
        }
        let _ = ConnectToken::try_from_bytes(&bytes[split + 1..]).map_err(|_| invalid())?;
        self.owned.push((path.to_path_buf(), bytes));
        Ok(())
    }
    pub fn private_key(&self) -> Key {
        self.key
    }
    pub fn endpoint(&self) -> SocketAddr {
        self.endpoint
    }
    /// Native operator selects the stable player; each invocation issues a new attempt.
    /// Keep this issuer alive for the run; do not reload it for each issue.
    pub fn issue(&mut self, player: u64, path: &Path) -> io::Result<u64> {
        self.issue_for(player, path, TOKEN_SECONDS.unsigned_abs())
    }
    /// The lifetime is unsigned: the builder reads a negative one as no expiry.
    /// No ticket may outlive an ordinary one.
    fn issue_for(&mut self, player: u64, path: &Path, lifetime_seconds: u32) -> io::Result<u64> {
        let lifetime_seconds = i32::try_from(lifetime_seconds)
            .ok()
            .filter(|seconds| *seconds <= TOKEN_SECONDS)
            .ok_or_else(invalid)?;
        if player == 0 || self.issued.len() >= LIMIT || !self.holds(path) {
            return Err(invalid());
        }
        let attempt = random_id()?;
        if !self.issued.insert(attempt) {
            return Err(invalid());
        }
        let mut user = [0u8; USER_DATA_BYTES];
        user[..8].copy_from_slice(b"WRECKS01");
        user[8..16].copy_from_slice(&player.to_le_bytes());
        user[16..24].copy_from_slice(&attempt.to_le_bytes());
        let token = ConnectToken::build(self.endpoint, PROTOCOL_ID, attempt, self.key)
            .expire_seconds(lifetime_seconds)
            .timeout_seconds(CONNECTION_TIMEOUT_SECONDS)
            .user_data(user)
            .generate()
            .map_err(|_| invalid())?
            .try_into_bytes()
            .map_err(|_| invalid())?;
        let mut bytes = self.endpoint.to_string().into_bytes();
        bytes.push(b'\n');
        bytes.extend_from_slice(&token);
        write_credential(path, &bytes)?;
        self.owned.push((path.to_path_buf(), bytes));
        Ok(attempt)
    }
    /// Explicit shutdown operation. Unknown/replaced contents are preserved and reported.
    pub fn cleanup(&mut self) -> io::Result<()> {
        for (path, bytes) in &self.owned {
            if files::read(path)? != *bytes {
                return Err(invalid());
            }
        }
        for (path, _) in &self.owned {
            files::remove(path)?;
        }
        self.owned.clear();
        Ok(())
    }
    /// Remove the server file once this process holds its key. Changed or missing
    /// contents are an error. Ownership ends only after the file is gone.
    fn retire_server_file(&mut self) -> io::Result<()> {
        let (path, bytes) = self.owned.first().ok_or_else(invalid)?;
        let mut current = files::read(path)?;
        let unchanged = current == *bytes;
        current.fill(0);
        if !unchanged {
            return Err(invalid());
        }
        files::remove(path)?;
        let (_, mut retained) = self.owned.remove(0);
        retained.fill(0);
        Ok(())
    }
    /// Remove the verified files after a failed step and keep its error.
    fn discard(mut self, error: io::Error) -> io::Error {
        match self.cleanup() {
            Ok(()) => error,
            Err(_) => io::Error::other(format!("{error}; credential cleanup also failed")),
        }
    }
}
#[cfg(feature = "server")]
impl Drop for ServerCredentials {
    fn drop(&mut self) {
        self.key.fill(0);
        for (_, bytes) in &mut self.owned {
            bytes.fill(0);
        }
    }
}
/// Load the bearer token without logging bytes. Endpoint is checked against native CLI intent.
pub fn read_ticket(path: &Path, expected_endpoint: SocketAddr) -> io::Result<ConnectToken> {
    let mut bytes = files::read(path)?;
    let split = bytes.iter().position(|b| *b == b'\n').ok_or_else(invalid)?;
    if bytes.len() - split - 1 != 2048
        || std::str::from_utf8(&bytes[..split]).map_err(|_| invalid())?
            != expected_endpoint.to_string()
    {
        return Err(invalid());
    }
    let token = ConnectToken::try_from_bytes(&bytes[split + 1..]).map_err(|_| invalid())?;
    bytes.fill(0);
    if token.expire_timestamp()
        <= std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .map_err(|_| invalid())?
            .as_secs()
    {
        return Err(invalid());
    }
    Ok(token)
}
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Admitted {
    pub player: u64,
    pub attempt: u64,
    pub generation: u64,
    pub replaced_attempt: Option<u64>,
}
#[derive(Default)]
pub struct Admission {
    active: HashMap<u64, Admitted>,
    seen: HashSet<u64>,
    generation: u64,
}
impl Admission {
    /// Call only on Lightyear's authenticated server connection, never guest/message data.
    /// Caller must retire replaced controls/leases before publishing the new baseline.
    pub fn admit(
        &mut self,
        client_id: u64,
        authenticated_user_data: &[u8; USER_DATA_BYTES],
    ) -> io::Result<Admitted> {
        let data = authenticated_user_data;
        if &data[..8] != b"WRECKS01"
            || data[24..].iter().any(|b| *b != 0)
            || self.seen.len() >= LIMIT
        {
            return Err(invalid());
        }
        let player = u64::from_le_bytes(data[8..16].try_into().map_err(|_| invalid())?);
        let attempt = u64::from_le_bytes(data[16..24].try_into().map_err(|_| invalid())?);
        if player == 0 || attempt == 0 || attempt != client_id || self.seen.contains(&attempt) {
            return Err(invalid());
        }
        let generation = self.generation.checked_add(1).ok_or_else(invalid)?;
        let admitted = Admitted {
            player,
            attempt,
            generation,
            replaced_attempt: self.active.get(&player).map(|old| old.attempt),
        };
        self.seen.insert(attempt);
        self.generation = generation;
        self.active.insert(player, admitted);
        Ok(admitted)
    }
    pub fn is_current(&self, player: u64, attempt: u64) -> bool {
        self.active
            .get(&player)
            .is_some_and(|p| p.attempt == attempt)
    }
    pub fn leave(&mut self, player: u64, attempt: u64) -> bool {
        if !self.is_current(player, attempt) {
            return false;
        }
        self.active.remove(&player);
        true
    }
}

/// Server-only request grammar: { label, endpoint, players, allow_lan? }.
/// Writes no secrets to stdout. Root is the native process working directory.
#[cfg(feature = "server")]
pub fn run_provision(request: &Path) -> Result<(), String> {
    #[derive(serde::Deserialize)]
    #[serde(deny_unknown_fields)]
    struct Request {
        label: String,
        endpoint: SocketAddr,
        players: Vec<u64>,
        #[serde(default)]
        allow_lan: bool,
    }
    fn perform(path: &Path) -> io::Result<()> {
        use std::io::Read;
        let mut bytes = Vec::new();
        std::fs::File::open(path)?
            .take(4097)
            .read_to_end(&mut bytes)?;
        if bytes.len() > 4096 {
            return Err(invalid());
        }
        let request: Request = toml::from_str(std::str::from_utf8(&bytes).map_err(|_| invalid())?)
            .map_err(|_| invalid())?;
        if request.players.is_empty()
            || request.players.len() as u64 > SESSION_TICKETS
            || request.players.contains(&0)
        {
            return Err(invalid());
        }
        let root = std::env::current_dir()?;
        let issuer = ServerCredentials::provision(
            &root,
            &request.label,
            request.endpoint,
            request.allow_lan,
        )?;
        let directory = root
            .join(".data/tmp")
            .join(format!("connect-{}", request.label));
        issuer.write_session(&directory, &request.players)
    }
    perform(request).map_err(|error| format!("development credential provisioning failed: {error}"))
}

#[cfg(feature = "server")]
impl ServerCredentials {
    /// Issue every ticket, then write the list that native startup adopts.
    /// Fixed names only. A failure removes the files written so far.
    fn write_session(mut self, directory: &Path, players: &[u64]) -> io::Result<()> {
        for (index, player) in players.iter().enumerate() {
            if let Err(error) =
                self.issue(*player, &directory.join(format!("client-{index}.token")))
            {
                return Err(self.discard(error));
            }
        }
        write_credential(
            &directory.join("tickets.list"),
            &(players.len() as u64).to_le_bytes(),
        )
        .map_err(|error| self.discard(error))
    }

    /// Use this for the separate --provision / --host CLI workflow.
    /// A failure after the server file loads removes every session file whose
    /// contents verify. Unverified contents are preserved.
    /// If the server file changed or vanished meanwhile, nothing is removed.
    /// After a successful load the server file is gone and only memory holds the key.
    pub fn load_session(directory: &Path) -> io::Result<Self> {
        let mut credentials = Self::load(&directory.join("server.bin"))?;
        let adopted = credentials
            .adopt_session(directory)
            .and_then(|()| credentials.retire_server_file());
        match adopted {
            Ok(()) => Ok(credentials),
            Err(error) => Err(credentials.discard(error)),
        }
    }

    /// Adopt the listed tickets. After a failure keep adopting the remaining
    /// fixed names, so the caller can remove them too.
    fn adopt_session(&mut self, directory: &Path) -> io::Result<()> {
        let path = directory.join("tickets.list");
        let listed = files::read(&path).and_then(|bytes| {
            let count = u64::from_le_bytes(bytes.as_slice().try_into().map_err(|_| invalid())?);
            if count == 0 || count > SESSION_TICKETS {
                return Err(invalid());
            }
            Ok((bytes, count))
        });
        let (count, mut result) = match listed {
            Ok((bytes, count)) => {
                self.owned.push((path, bytes));
                (count, Ok(()))
            }
            Err(error) => (SESSION_TICKETS, Err(error)),
        };
        for index in 0..count {
            let ticket = directory.join(format!("client-{index}.token"));
            result = result.and(self.track_ticket(&ticket));
        }
        result
    }
}

#[cfg(all(test, feature = "server"))]
mod tests {
    use super::*;

    /// A private session directory. `root` holds only this case.
    fn provisioned(name: &str) -> (PathBuf, PathBuf, ServerCredentials) {
        let root = std::env::temp_dir().join(format!("wreckshop-{name}-{}", std::process::id()));
        std::fs::create_dir_all(root.join(".data/tmp")).unwrap();
        let endpoint = "127.0.0.1:47103".parse().unwrap();
        let credentials = ServerCredentials::provision(&root, name, endpoint, false).unwrap();
        let directory = root.join(".data/tmp").join(format!("connect-{name}"));
        (root, directory, credentials)
    }

    fn remaining(directory: &Path) -> Vec<String> {
        let mut names: Vec<_> = std::fs::read_dir(directory)
            .unwrap()
            .map(|entry| entry.unwrap().file_name().into_string().unwrap())
            .collect();
        names.sort();
        names
    }

    /// A loopback address that was free a moment ago. A ticket names it.
    fn free_endpoint() -> SocketAddr {
        std::net::UdpSocket::bind("127.0.0.1:0")
            .unwrap()
            .local_addr()
            .unwrap()
    }

    /// The game's server, listening at `endpoint` with `key`.
    fn host(endpoint: SocketAddr, key: Key) -> bevy::prelude::App {
        use crate::shared::networking::{ProjectVersion, start_server};
        use lightyear::prelude::server::{NetcodeConfig, NetcodeServer};

        // Literals: no exported project is read. Only the protocol report prints the version.
        let mut app = crate::server::app(crate::runtime::addon_host::Selection {
            experience: "movement".into(),
            mode: Some("movement".into()),
            client: Vec::new(),
            server: Vec::new(),
        });
        app.insert_resource(ProjectVersion {
            schema: 1,
            digest: [1; 32],
        });
        start_server(
            &mut app,
            endpoint,
            NetcodeServer::new(NetcodeConfig {
                protocol_id: PROTOCOL_ID,
                private_key: key,
                client_timeout_secs: CONNECTION_TIMEOUT_SECONDS,
                ..Default::default()
            }),
        );
        app.finish();
        app.cleanup();
        app.update();
        app
    }

    /// The connect token a ticket file ends with.
    fn connect_token(ticket: &Path) -> Vec<u8> {
        let mut bytes = files::read(ticket).unwrap();
        bytes.split_off(bytes.len() - 2048)
    }

    /// The request a client sends: its kind byte, then the token's version,
    /// protocol, expiry, nonce and private data.
    fn request(token: &[u8]) -> Vec<u8> {
        [&[0][..], &token[..21], &token[29..1085]].concat()
    }

    /// Offer each ticket in turn to the game's server holding `key`. Returns, per
    /// ticket, the server's errors and the kind of its reply.
    fn answers(
        endpoint: SocketAddr,
        key: Key,
        tickets: &[&Path],
    ) -> Vec<(Vec<String>, Option<u8>)> {
        use bevy::prelude::Messages;
        use lightyear::netcode::NetcodeServerError;
        use std::net::UdpSocket;
        use std::time::{Duration, Instant};

        let mut app = host(endpoint, key);
        let socket = UdpSocket::bind("127.0.0.1:0").unwrap();
        socket.connect(endpoint).unwrap();
        socket.set_nonblocking(true).unwrap();
        tickets
            .iter()
            .map(|ticket| {
                socket.send(&request(&connect_token(ticket))).unwrap();
                let deadline = Instant::now() + Duration::from_secs(5);
                let mut reply = [0; 2048];
                loop {
                    app.update();
                    let errors: Vec<String> = app
                        .world_mut()
                        .resource_mut::<Messages<NetcodeServerError>>()
                        .drain()
                        .map(|refused| refused.error.to_string())
                        .collect();
                    let kind = socket.recv(&mut reply).ok().map(|_| reply[0] & 0xF);
                    if !errors.is_empty() || kind.is_some() {
                        return (errors, kind);
                    }
                    // Returned, not asserted, so the test key is still removed.
                    if Instant::now() >= deadline {
                        return (vec!["neither refused nor answered".to_string()], None);
                    }
                    std::thread::sleep(Duration::from_millis(1));
                }
            })
            .collect()
    }

    include!("cases/connection/failed_session_load_removes_credential_files.rs");
    include!("cases/connection/failed_ticket_list_write_removes_credential_files.rs");
    include!("cases/connection/partial_credential_write_removes_only_its_own_file.rs");
    include!("cases/connection/a_closed_link_leaves_no_address_on_the_host.rs");
    include!("cases/connection/a_handshake_must_finish_before_its_ticket_expires.rs");
    include!("cases/connection/an_expired_ticket_is_refused_and_a_live_one_is_answered.rs");
    include!("cases/connection/loaded_session_removes_key_file.rs");
    include!("cases/connection/only_a_clients_own_leave_is_recorded.rs");
    include!("cases/connection/a_copied_request_never_moves_the_connection.rs");
    include!("cases/connection/control_publication_never_shows_a_partial_file.rs");
}
