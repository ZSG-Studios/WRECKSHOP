// Modified by WRECKSHOP. See markdowns/upstreams.md for the local changes.
mod base;

#[cfg(feature = "avian")]
mod avian;
mod connection;
#[cfg(feature = "avian")]
mod deterministic;
mod diff;
mod hierarchy;
mod input;
mod messages;
mod prediction;
mod replication;
// mod replication_advanced;
mod visibility;
