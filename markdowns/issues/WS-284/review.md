# Review

[Overview](README.md)

2027-01-01 UTC. Tooling & Builds inspected the tracked repository during C22 and found a single occurrence of the wrapper name, its definition. On integration, the owner verified all six calls to the underlying helpers in [cargo.lua](../../../tools/pipeline/domains/build/cargo.lua) and [trial_rust.lua](../../../tools/pipeline/domains/launch/trial_rust.lua). Reinserting the exact removed block at its former position reproduced the full preimage. The installed file contained only that deletion.

Independent J17 review is pending. Review the exact installed SHA-256, the live ordinary and trial caller paths, and the file's membership in both helper and role fingerprints. No independent acceptance or runtime result has been recorded.

2027-01-01 UTC · Independent source review passed on main at `eb71d7399093866ad031a41db1519c8a158bf0cc`. Formation recorded the replacement review accepted for the earlier J17 assignment. The installed [private files source](../../../tools/pipeline/domains/build/private_files.lua) SHA-256 is `F553AD0E8A9855DDA7F4C44E1CBFEF7A33DACF456A93FB119EE3DEC4D5B8988A`. The nine-line diff removes only the unused `with_trial_harness` wrapper and its comment. All six calls to the shared helpers remain in [Cargo](../../../tools/pipeline/domains/build/cargo.lua) and [trial Rust](../../../tools/pipeline/domains/launch/trial_rust.lua). Review also confirmed that this Lua source feeds the helper and role fingerprints. No additional source repair was identified. The focused checks in [verification](verification.md) and requalification of ordinary, trial and compact receipts on the changed inputs still require the applicable MAIN releases.
