// The Windows product builder binds this crate to its reviewed source bytes.
#[cfg(all(windows, not(test)))]
const _: Option<&str> = option_env!("WRECKSHOP_PRODUCT_GAME_INPUT_SHA256");

#[path = "addon-host/mod.rs"]
pub mod addon_host;
#[path = "bindings/mod.rs"]
pub mod bindings;
pub mod launch;
pub mod selection;
pub mod startup;
#[cfg(feature = "server")]
pub mod supervisor;
