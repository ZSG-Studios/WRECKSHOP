# Repair

[Overview](README.md)

## 2027-01-01 · C24 integration

Applied to [full_display_input.lua](../../../tools/pipeline/domains/rendering/full_display_input.lua) on local main baseline `eb71d7399093866ad031a41db1519c8a158bf0cc`. Before SHA-256 `A0F70D0E2EA2B2E0BABC43D8311A6B0C66934A757E6A54937E4E4C50004C900D`. Installed SHA-256 `9C237FBCC8B70C273CE1825F0F01EB743147975B82D48F08E272127FFF2C4A96`.

```diff
-function build(s, src, identity, completions, review)
+local function build(s, src, identity, completions, review)
-function write(s, src, identity, completions, review, destination)
+local function write(s, src, identity, completions, review, destination)
```

The [gameplay review](../../../tools/pipeline/domains/gameplay/live.lua) and [registered fixture](../../../tools/tests/suites/gameplay-d29/cases/full-display-input-from-closed-run.lua) import the producer and invoke `record`. `record` still calls `write`, which writes the built input and obtains its original digest. The two declarations now expose only the entry used by those callers. The change preserves receipt construction and refusal handling.
