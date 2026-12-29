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
/// Opaque server material; deliberately no Debug or serialization implementation.
#[cfg(feature = "server")]
pub struct ServerCredentials {
    key: Key,
    endpoint: SocketAddr,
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
        files::write_new(&path, &bytes)?;
        Ok(Self {
            key,
            endpoint,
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
        let retained = bytes.clone();
        bytes.fill(0);
        Ok(Self {
            key,
            endpoint,
            owned: vec![(path.to_path_buf(), retained)],
            issued: HashSet::new(),
        })
    }
    /// Adopt only an explicitly known ticket after loading an existing server file.
    /// Startup/launcher must supply its original ticket list; never sweep the directory.
    pub fn track_ticket(&mut self, path: &Path) -> io::Result<()> {
        if self.owned.len() >= LIMIT
            || path.parent() != self.owned[0].0.parent()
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
        if player == 0 || self.issued.len() >= LIMIT || path.parent() != self.owned[0].0.parent() {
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
            .expire_seconds(TOKEN_SECONDS)
            .timeout_seconds(CONNECTION_TIMEOUT_SECONDS)
            .user_data(user)
            .generate()
            .map_err(|_| invalid())?
            .try_into_bytes()
            .map_err(|_| invalid())?;
        let mut bytes = self.endpoint.to_string().into_bytes();
        bytes.push(b'\n');
        bytes.extend_from_slice(&token);
        files::write_new(path, &bytes)?;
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
        if request.players.is_empty() || request.players.len() > 64 || request.players.contains(&0)
        {
            return Err(invalid());
        }
        let root = std::env::current_dir()?;
        let mut issuer = ServerCredentials::provision(
            &root,
            &request.label,
            request.endpoint,
            request.allow_lan,
        )?;
        let directory = root
            .join(".data/tmp")
            .join(format!("connect-{}", request.label));
        for (index, player) in request.players.iter().enumerate() {
            if let Err(error) =
                issuer.issue(*player, &directory.join(format!("client-{index}.token")))
            {
                let _ = issuer.cleanup();
                return Err(error);
            }
        }
        // Fixed names only. Native server startup adopts this list before hosting.
        files::write_new(
            &directory.join("tickets.list"),
            &(request.players.len() as u64).to_le_bytes(),
        )?;
        Ok(())
    }
    perform(request).map_err(|_| {
        "development credential provisioning failed; private run state preserved".into()
    })
}

#[cfg(feature = "server")]
impl ServerCredentials {
    /// Use this for the separate --provision / --host CLI workflow.
    pub fn load_session(directory: &Path) -> io::Result<Self> {
        let mut credentials = Self::load(&directory.join("server.bin"))?;
        let path = directory.join("tickets.list");
        let bytes = files::read(&path)?;
        let count = u64::from_le_bytes(bytes.as_slice().try_into().map_err(|_| invalid())?);
        if count == 0 || count > 64 {
            return Err(invalid());
        }
        for index in 0..count {
            credentials.track_ticket(&directory.join(format!("client-{index}.token")))?;
        }
        credentials.owned.push((path, bytes));
        Ok(credentials)
    }
}
