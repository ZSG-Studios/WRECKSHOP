# Repair

[Overview](README.md)

The history helper used two unit-returning assertions as if they yielded fallible values. Removing the two trailing error-propagation operators keeps both assertions and the surrounding fallible history lookup. The first diagnostic package succeeded after the source change.

## Applied source

In [history_cases.rs](../../../tools/pipeline/domains/build/consumers_native/src/history_cases.rs), the applied change removed the trailing question mark from the two reported unit-returning assertions at original lines 161 and 164. The question mark on the inner fallible history lookup stayed in place. The 2026-12-29 fix was applied on `0a8f2f601cb19dba17bdd37839a6b3454dc606a3`, from SHA-256 `4D54610727313969B5D1A79140BB8F1FCE50D168C9359CAC5896408D2F4851CA` to `ED5DBE44CFF8AA6D15E04CEEF92FC7017CD53ECF111DE113F057D8E2B901E60F`. The ordinary package closure later used the separately integrated [Rust package input collector](../../../tools/pipeline/domains/backlog/rust.lua) with fingerprint prefix `30D0B6D2`. That input rebind and the original two-character compile fix are separate changes.
