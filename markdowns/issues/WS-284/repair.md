# Repair

[Overview](README.md)

2027-01-01 UTC. On base `eb71d7399093866ad031a41db1519c8a158bf0cc`, applied a deletion-only change in [tools/pipeline/domains/build/private_files.lua](../../../tools/pipeline/domains/build/private_files.lua). Preimage `F4344FCC63CA0AC9F56B89BA3290258C753F65CF9522461FB2AFBAF1F24F5418`. Installed SHA-256 `F553AD0E8A9855DDA7F4C44E1CBFEF7A33DACF456A93FB119EE3DEC4D5B8988A`.

The removed public-source hunk was:

~~~diff
--- a/tools/pipeline/domains/build/private_files.lua
+++ b/tools/pipeline/domains/build/private_files.lua
@@ -222,9 +221,0 @@
--- Trial callers already retained and checked the exact Cargo compiler artifact.
--- They pass the native target root (without a target triple subdirectory).
-function with_trial_harness(ctx,e,target,executable,options,action)
-    primary(ctx,e)
-    local dir,binding = harness(ctx,e,{"test","-p","wreckshop"},target,executable)
-    assert(dir and binding,"missing original native trial harness binding")
-    return with_harness(ctx,e,dir,options,action,binding)
-end
-
~~~

[trial_rust.lua](../../../tools/pipeline/domains/launch/trial_rust.lua) still selects the original Cargo artifact, calls `harness` and `with_harness`, and checks the executable and adjacent helper before and after the supervised child. [cargo.lua](../../../tools/pipeline/domains/build/cargo.lua) still uses the same shared functions on its ordinary paths. No replacement wrapper is needed. Checkout, pin, sidecar and receipt code remains byte-identical.
