# Repair

[Overview](README.md)

On 2026-12-30, Native Guests changed the shared C/C++ wasm linker invocation to use `--no-stack-first`. It retained global base 1024, stack 4096 and one fixed 65,536-byte page. The guest-sdk-isolation case compares the complete production C and C++ argument vectors. The Luau route is tracked separately in [WS-180](../WS-180/README.md).

## Applied source

Applied source is [`tools/pipeline/domains/backlog/guest_compile.lua`](../../../tools/pipeline/domains/backlog/guest_compile.lua) and [`tools/tests/suites/discovery/cases/guest-sdk-isolation.lua`](../../../tools/tests/suites/discovery/cases/guest-sdk-isolation.lua). The reviewed C-family postimage was `F90D98573A465F6BE361898CB659E88AF534F37BA572A5B898D8D4DD1481FAB3`; the ordinary producer used combined postimage `D44BAB2E5154FB9EF38CEE1823B65AEED471C54D10851AACBA0B316BBDA54DE1`. Exact safe argument delta for the shared C-family link is the addition of `--no-stack-first`.
