# Review

[Overview](README.md)

## 2027-01-01 — Build · Packaging source readback

The owner compared the two installed files with baseline `eb71d739` and matched the exact SHA-256 pairs in [Repair](repair.md). This was an owner readback.

- [The primary entry](../../../tools/pipeline/core/entry.lua#L171) calls the registered router. [The router](../../../tools/pipeline/core/commands.lua#L194) binds labels and retention for ABI and world, preserves the CPU linker input pair, and returns registered selectors before invoking a build provider. The six aliases remain `target`, `abi`, `world`, `startup`, `check-rust-worker`, and `startup-blank`.
- [The setup fixture](../../../tools/pipeline/domains/build/target_tools.lua#L65) directly calls `build.run` with `setup`. The slot runner still reaches the slot lifecycle through the separate `run_slot` function.
- [The proof wrapper](../../../tools/pipeline/domains/build/proof.lua) and [consumer path](../../../tools/pipeline/domains/build/consumers.lua) call the named history methods. The [history suite coordinator](../../../tools/tests/suites/build-run-history/run.lua) reaches the consumer bridge directly. The public `stale` route is the sole caller of the renamed history method.

## 2027-01-01 — Build · Dependencies independent review

Static review passed on baseline `eb71d739` and installed SHA-256 prefixes `064F98B9` for `core/build.lua` and `97ED89B7` for `domains/build/history.lua`. Both full digests match [Repair](repair.md). The installed hunks match the earlier independent review.

- All six aliases still return registered selectors through [commands.lua](../../../tools/pipeline/core/commands.lua#L194) before provider dispatch. The common verification path and Linux CPU linker input binding are intact. The direct fixture still calls `build.run` with `setup`.
- The public `stale` call still passes the same action and inputs to the native history bridge and prints sorted subjects. The named claim, receipt and retention callers and the slot guards are unchanged.

After MAIN releases the exact inputs, verify pinned Lua syntax, the four public Windows alias routes, public `stale` output and all 11 `run-history` cases. The focused `upstream-check-staleness` case covers the native rule. Public dispatch requires its own proof. Keep the two Linux alias obligations for a separately authorized Linux run. Any changed input requires rebinding its affected evidence.
