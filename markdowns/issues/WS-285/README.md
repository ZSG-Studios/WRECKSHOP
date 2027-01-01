# WS-285 — Remove redundant build alias and history dispatch

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Integrated pending offline verification

**Owner** Build · Packaging, with Build · Dependencies assigned independent review

**Next** Complete independent review of the two installed Lua files, then under MAIN’s exact release run the pinned Lua parse, public alias checks, and offline history checks.

## Finding

The registered command router resolves six build aliases before it calls the build provider. The provider still carried a second alias table and a local suite launcher that the aliases could never reach. The history module also exposed a generic dispatcher even though its only caller selected the public `stale` command. This was a source-audit finding. A user-facing failure was not observed.

## Repair and review

Build · Packaging removed the fallback table and its local helper from the build provider, then changed the sole history caller to invoke `stale(ctx)`. The registered alias table, its argument binding, the setup and slot paths, and the named history operations `claim`, `receipt`, and `retain` remain in place. The installed source digests start with `064F98B9` and `97ED89B7` on baseline `eb71d739`. The owner matched the caller paths and the installed diff. Independent review of these exact bytes is pending.

## Verification

The owner confirmed the two-file source diff and prepared a syntax-only input set. No matching parser or execution result is recorded. After review and release, check the registered Windows aliases `target`, `abi`, `world`, and `startup blank`, then exercise public `stale` and `run-history` with all 11 registered cases. Keep the Linux compatibility alias obligations separate and execute them only under separate platform authorization. The focused history fixture can verify the native staleness rule but does not exercise the public `stale` caller.

## History

- 2027-01-01 · Build · Packaging identified both redundant dispatch paths during the C22 source audit.
- 2027-01-01 · C24 integrated the two Lua changes and verified their source identities and caller paths.
- 2027-01-01 · Prepared syntax and verification intake under w28, then recorded it in this folder under i32. Independent review and execution remain pending.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
