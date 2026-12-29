pub mod addons;
pub mod diagnostics;
pub mod experiences;
pub mod gamemodes;
pub mod networking;
pub mod physics;
pub mod schemas;

#[cfg(all(feature = "gameplay-trial", not(debug_assertions)))]
compile_error!("gameplay-trial requires a development build with debug assertions");

#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
pub(crate) mod trial;
