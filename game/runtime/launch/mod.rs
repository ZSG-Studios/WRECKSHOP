#[cfg(all(windows, feature = "server"))]
pub(crate) mod requested_profiles;
#[cfg(all(windows, debug_assertions))]
pub(crate) mod h11_startup;
#[cfg(all(windows, debug_assertions))]
pub(crate) mod contact_denial_startup;
#[cfg(all(windows, debug_assertions, feature = "server"))]
mod fixture_io_owner;
#[cfg(all(
    windows,
    debug_assertions,
    any(feature = "gameplay-trial", feature = "server")
))]
mod fixture_owned;
#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
pub(crate) mod gameplay;
#[cfg(all(windows, debug_assertions, feature = "gameplay-trial"))]
pub(crate) mod gameplay_entry;
#[cfg(all(windows, debug_assertions, feature = "server"))]
pub(crate) mod ordinary_full_fixture;
#[cfg(all(windows, debug_assertions, feature = "server"))]
pub(crate) mod ordinary_full_startup;

use std::{
    ffi::{OsStr, OsString},
    path::PathBuf,
};

#[cfg(any(feature = "client", feature = "server"))]
use std::net::SocketAddr;

const COMMON_USAGE: &str = "usage: wreckshop [--catalog [experience-id | addon-id] | --startup <packages> <experience-id>]";
const CATALOG_USAGE: &str = "usage: wreckshop --catalog [experience-id | addon-id]";
const STARTUP_USAGE: &str = "usage: wreckshop --startup <packages> <experience-id>";
#[cfg(feature = "server")]
const HOST_USAGE: &str = "usage: wreckshop --host <experience> <bind> <session-dir>";
#[cfg(all(windows, feature = "server"))]
const HOST_PROFILES_USAGE: &str = "usage: wreckshop --host <experience> <bind> <session-dir> --requested-profiles <path>";
#[cfg(feature = "server")]
const PROVISION_USAGE: &str = "usage: wreckshop --provision <request-file>";
#[cfg(feature = "client")]
const JOIN_USAGE: &str =
    "usage: wreckshop --join <experience> <server> <connection-file> [--script <path>]";

#[cfg(feature = "server")]
pub(crate) struct ServerConfig {
    pub(crate) experience: String,
    pub(crate) bind: SocketAddr,
    pub(crate) session_dir: PathBuf,
}

#[cfg(feature = "client")]
pub(crate) struct ClientConfig {
    pub(crate) experience: String,
    pub(crate) server: SocketAddr,
    pub(crate) connection_file: PathBuf,
    pub(crate) script: Option<PathBuf>,
}

/// Parse the full command before initializing any role services.
pub(crate) enum Launch {
    #[cfg(feature = "client")]
    Local,
    Catalog(Option<String>),
    Startup {
        packages: PathBuf,
        experience: String,
    },
    #[cfg(feature = "server")]
    Host(ServerConfig),
    #[cfg(all(windows, feature = "server"))]
    HostWithProfiles { config: ServerConfig, profiles_file: PathBuf },
    #[cfg(feature = "server")]
    Provision(PathBuf),
    #[cfg(feature = "client")]
    Join(ClientConfig),
}

impl Launch {
    pub(crate) fn parse(args: &[OsString]) -> Result<Self, String> {
        let Some((flag, rest)) = args.split_first() else {
            #[cfg(feature = "client")]
            return Ok(Self::Local);
            #[cfg(not(feature = "client"))]
            return Err(usage());
        };
        match (flag.to_str(), rest) {
            (Some("--catalog"), []) => Ok(Self::Catalog(None)),
            (Some("--catalog"), [id]) => Ok(Self::Catalog(Some(operand_id(id, CATALOG_USAGE)?))),
            (Some("--catalog"), _) => Err(CATALOG_USAGE.into()),
            (Some("--startup"), [packages, experience]) => Ok(Self::Startup {
                packages: operand_path(packages, STARTUP_USAGE)?,
                experience: operand_id(experience, STARTUP_USAGE)?,
            }),
            (Some("--startup"), _) => Err(STARTUP_USAGE.into()),
            #[cfg(all(windows, feature = "server"))]
            (Some("--host"), [experience, bind, session_dir, option, profiles_file])
                if option == "--requested-profiles" => {
                let (experience, bind, session_dir) =
                    role_operands(experience, bind, session_dir, HOST_PROFILES_USAGE)?;
                Ok(Self::HostWithProfiles {
                    config: ServerConfig { experience, bind, session_dir },
                    profiles_file: operand_path(profiles_file, HOST_PROFILES_USAGE)?,
                })
            }
            #[cfg(feature = "server")]
            (Some("--host"), [experience, bind, session_dir]) => {
                let (experience, bind, session_dir) =
                    role_operands(experience, bind, session_dir, HOST_USAGE)?;
                Ok(Self::Host(ServerConfig {
                    experience,
                    bind,
                    session_dir,
                }))
            }
            #[cfg(feature = "server")]
            (Some("--host"), _) => Err(HOST_USAGE.into()),
            #[cfg(feature = "server")]
            (Some("--provision"), [request_file]) => {
                operand_path(request_file, PROVISION_USAGE).map(Self::Provision)
            }
            #[cfg(feature = "server")]
            (Some("--provision"), _) => Err(PROVISION_USAGE.into()),
            #[cfg(feature = "client")]
            (Some("--join"), [experience, server, connection_file, tail @ ..]) => {
                let script = match tail {
                    [] => None,
                    [flag, path] if flag == "--script" => Some(operand_path(path, JOIN_USAGE)?),
                    _ => return Err(JOIN_USAGE.into()),
                };
                let (experience, server, connection_file) =
                    role_operands(experience, server, connection_file, JOIN_USAGE)?;
                Ok(Self::Join(ClientConfig {
                    experience,
                    server,
                    connection_file,
                    script,
                }))
            }
            #[cfg(feature = "client")]
            (Some("--join"), _) => Err(JOIN_USAGE.into()),
            _ => Err(usage()),
        }
    }
}

fn usage() -> String {
    [
        COMMON_USAGE,
        #[cfg(feature = "client")]
        JOIN_USAGE,
        #[cfg(feature = "server")]
        HOST_USAGE,
        #[cfg(feature = "server")]
        PROVISION_USAGE,
    ]
    .join("\n")
}

#[cfg(any(feature = "server", feature = "client"))]
fn role_operands(
    experience: &OsStr,
    address: &OsStr,
    path: &OsStr,
    usage: &str,
) -> Result<(String, SocketAddr, PathBuf), String> {
    let experience = operand_id(experience, usage)?;
    let address = address
        .to_str()
        .and_then(|address| address.parse().ok())
        .ok_or_else(|| usage.to_owned())?;
    Ok((experience, address, operand_path(path, usage)?))
}

fn operand_id(id: &OsStr, usage: &str) -> Result<String, String> {
    id.to_str()
        .filter(|id| !id.is_empty() && !id.starts_with('-'))
        .map(str::to_owned)
        .ok_or_else(|| usage.to_owned())
}

fn operand_path(path: &OsStr, usage: &str) -> Result<PathBuf, String> {
    if path.is_empty() || path.as_encoded_bytes().starts_with(b"-") {
        return Err(usage.to_owned());
    }
    Ok(path.into())
}
