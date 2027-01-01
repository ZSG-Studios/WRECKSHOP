# Verification

[Overview](README.md)

2026-12-31 — MAIN accepted the following original recorded passes:

- `native-rust-server/idle-writer-flushes-rows-before-finish` (`EEE3B22A`).
- `native-rust-server/dropped-sink-writes-every-accepted-row` (`7BF6D83F`).
- `native-rust-server/facts-written-after-close-reach-the-journal-once` (`23AB7C38`).

The identifiers are recorded result digest prefixes. The three cases qualify the shutdown and journal paths they exercised.
