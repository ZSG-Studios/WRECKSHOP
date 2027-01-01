# Repair

[Overview](README.md)

2027-01-01 · Applied a ten-line deletion in [tools/pipeline/domains/build/target_source.lua](../../../tools/pipeline/domains/build/target_source.lua) at base `eb71d7399093866ad031a41db1519c8a158bf0cc`. The preimage SHA-256 was `4E6B71D544EECA81C8B74C211B9BB3E70F2BB0EBA9C947184E3A6F14F7C69C86`. The installed postimage SHA-256 is `02F815ACE3D4F5533DA651720465474DD84F3887834FA559248044681BE6B979`.

The removed branch built a compatibility exception for an absent file. The manifest reads, component sorting and combined pin existed solely for that exception. Actual Rust and package manifests, the Windows and Unix backends, and toolchain archives are outside the change. The existing JSON import still serves linker flag and planted source-name controls.

```diff
@@ -38,10 +37,0 @@ local function exceptions(root)
-    if os.isfile(path.join(root, pins)) then
-        local rust = json.loadfile(path.join(root, pins))
-        local packages = json.loadfile(path.join(root, "tools/pipeline/backends/windows/packages.json"))
-        local items = {}
-        for name, value in pairs(rust.Components) do table.insert(items, name .. "=" .. value) end
-        table.sort(items)
-        local pin = table.concat({rust.Version .. "-" .. rust.Target, table.concat(items, " "),
-                                  table.concat(rust.ImportLibraries, " "), packages.zig.Hash}, " ")
-        keep("tools/pipeline/backends/windows/backlog-tools.json", '"pin": "' .. pin .. '"')
-    end
```
