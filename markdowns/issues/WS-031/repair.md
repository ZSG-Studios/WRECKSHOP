# Repair

[Overview](README.md)

AS26 — Permit a terminal line before its joined Render counter line. Require the authentic unique counter in the original horizon and the exact frame key. strict chronology applies within each stream.

## Source changes and identities

Historical diagnostic-only change on revision `514206316272f87f36adf7be711e82b1d9e206b3`. Before: AS25 reader `576C101501CD0F81B924877FEDDB563CC29AB28C4E7886ADF9D012A0277375DC` required the Render counter line before the App terminal. After: AS26 `4C6C027B93E6244D619223B5419617F4F4C5A2BE532717119454FFCFB5B176D6` removed that single cross-thread line-order comparison and retained exact key and range checks. No tracked product patch was part of this disposition.

Public source readback:

- `game/client/rendering/frame_control.rs` at `0970085932E879352ABC5F614BC82C8715563E2261FD800ECA9BF908E3B48FF3`.
