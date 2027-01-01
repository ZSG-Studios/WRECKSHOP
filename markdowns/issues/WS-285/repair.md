# Repair

[Overview](README.md)

## 2027-01-01 — Integrated source changes

Baseline revision `eb71d7399093866ad031a41db1519c8a158bf0cc`. Build · Packaging applied these two changes to the working source.

| Source | Before SHA-256 | Installed SHA-256 |
| --- | --- | --- |
| [tools/pipeline/core/build.lua](../../../tools/pipeline/core/build.lua) | `C18C9C3D3460CC144239C9D2D73A2DE1AF1257ADE8696226C7AB084FC43B9D45` | `064F98B9619FF8D33F28296B1C65C6653B6630D18C454D1757DA27BBC941D27A` |
| [tools/pipeline/domains/build/history.lua](../../../tools/pipeline/domains/build/history.lua) | `FF4D28E06685AE76D4B928096029BBAE9C2C06B52F0123196817C5403E10B3C2` | `97ED89B797F79F6ED2792E9AA87AC1BB0D26FE2D52E44DE8DDA48CBFAF84F557` |

The build provider lost only its local `suite(ctx, selector)` helper, the six-entry fallback table and its conditional call, and the former history method name. The existing [registered aliases](../../../tools/pipeline/core/commands.lua#L194) continue to reach the common registry and runner. The direct [setup refusal fixture](../../../tools/pipeline/domains/build/target_tools.lua#L65) still calls `build.run` with `command = "setup"`.

The call in the `stale` branch changed from `domain("history").run(ctx)` to `domain("history").stale(ctx)`. The history module replaced its generic `run(ctx)` with the following named route.

```lua
function stale(ctx)
    return request(ctx, "stale", ctx.inputs or {})
end
```

The request still receives the same inputs and reaches the existing history bridge. The build provider still checks that `stale` has no subject and prints the returned subjects in sorted order. The history claim, receipt, retention and slot checks were outside the edit.
