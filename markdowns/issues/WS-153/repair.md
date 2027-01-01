# Repair

[Overview](README.md)

On 2026-12-29, Test Infrastructure first adjusted the recognizer and then narrowed the exception in TI114 to the server timing test module. The correction accepts an intervening expected-panic attribute while retaining exact registration and matching rules. The original EN75 result was a layout failure rather than an execution of the omitted case. The portable implementation lives in [layout_rust.lua](../../../tools/pipeline/domains/verification/layout_rust.lua).

## Source changes

The portable fix is applied in [tools/pipeline/domains/verification/layout_rust.lua](../../../tools/pipeline/domains/verification/layout_rust.lua). Public checkpoint `dca92ed003215a5b0d636b6ec38d0a2bb7827043` contains source blob `38b9c7f374d99a66e0dc801f01749b1c71d48121`. The historical script review checked `BA56A904` → `8FC92A4A` for the timing-only change. The older source is superseded by the portable reader; an immutable public revision containing the exact old-script diff is unknown.
