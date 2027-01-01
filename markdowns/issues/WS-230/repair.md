# Repair

[Overview](README.md)

On 2026-12-31, Server scoped launcher declarations, imports, and helpers to the configurations that use them. The affected areas include the launch module, fixture code, ordinary Full fixture, H11 startup, and trial launcher data. The repair changed build declarations only. A separate logging proposal was set aside when MAIN chose the existing server check as evidence.

## Applied source

The accepted second repair was applied to the following launcher files. SHA-256 prefixes identify the recorded save preimages and postimages.

| Repo-relative path | Before | After |
| --- | --- | --- |
| `game/runtime/launch/mod.rs` | `B00936D4` | `AD6E3711` |
| `game/runtime/launch/fixture_owned.rs` | `7981863F` | `CF24F91C` |
| `game/runtime/launch/gameplay_files.rs` | `AFF91F78` | `72DE4B43` |
| `game/runtime/launch/ordinary_full_fixture.rs` | `6860F65C` | `0283215C` |
| `game/runtime/launch/h11_startup.rs` | `5CC100F4` | `720D1DEB` |
| `game/runtime/launch/gameplay_entry.rs` | `4435346C` | `1A8A2DD3` |
| `game/runtime/launch/gameplay_fixture.rs` | `536685A6` | `B5FDC5B6` |
| `game/runtime/launch/gameplay_wire.rs` | `7D210755` | `684174BB` |

Feature scoping keeps declarations and imports available in the build configurations that use them. Unknown: a separate compile script change attributable to this issue.
