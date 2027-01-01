# Repair

[Overview](README.md)

On 2026-12-30, Script Runtimes corrected the Luau reactor's guest-side linkage. Native Guests integrated that change without modifying the direct C/C++ path or the existing worker contract. The expected outward behavior stayed the same: load the Luau guest and complete all registered ABI exchanges.

## Applied source

Applied source is [`tools/pipeline/domains/backlog/guest_compile.lua`](../../../tools/pipeline/domains/backlog/guest_compile.lua) `F90D9857` → `D44BAB2E5154FB9EF38CEE1823B65AEED471C54D10851AACBA0B316BBDA54DE1`, and [`sdk/runtimes/luau/adapter.cpp`](../../../sdk/runtimes/luau/adapter.cpp) postimage `E621CE1FA3C7C6C8E68287035AD9FDF9EF2DAB34F5B2A9DDCE284E5537D90444`. The linker added a Luau-only guest adapter binding; the prior adapter digest is Unknown. The public behavioral change is removal of the unresolved reactor import with the existing exports preserved.
