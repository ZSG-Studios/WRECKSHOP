# WS-111 — Forward the explicit typed fixture to Full startup

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Pending live verification
**Owner** Tooling & Builds
**Next** When MAIN releases ordinary FullDisplay, verify typed fixture admission and native application on the original Host.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

The existing Xmake Full invocation cannot pass the typed fixture selection and has no explicit opt-in for the independently reviewed scenario.

## Repair and review

RP60 independently verified TB64 forwarding and original-mode controls. DB106 owns the session-side implementation and review. The current route forwards the explicit reviewed fixture digest through normal Xmake parsing, checks the staged scenario identity and selects the matching FullDisplay input. Omitted selection keeps the ordinary route. Wrong mode and command, invalid or repeated selections, and incompatible scenario claims retain their refusal boundaries.

## Verification

The registered [ordinary-full-option-refusals](../../../tools/tests/suites/launch-entry/cases/ordinary-full-option-refusals.lua) check passed offline with matching reviewed sources. The inspected refusal source SHA-256 is 8837C1A12CE01F25E0B94D592CE61556CF3BCD64E9BB041CCD1F76E0FDFA3F98. The option and Full provider source pins are ADD5BC62B3C4A526E55DBEDFB3BE0B7E7BE3DC81D357A846AD2E15B9A05140E2 and 06FA886E08E74660E3C9A12D2F8BFA2EB2D2B61B80D4C7CC93586DCF72F315B5.

After MAIN releases the ordinary Windows FullDisplay original, prove explicit typed admission with current staged roles, adjacent pins and independent scenario review. Match the selected original Host and B:1 admission to the single native application before the first registered trigger, and match its retained request and result to the closed Host and authority originals. Preserve omitted and wrong-mode control evidence separately. Actual qualifying Full admission is Unknown.

## History

- 2027-01-01 — Reviewed the current source and retained evidence. Live verification remains pending.
- Earlier register intake (date Unknown):
  > Wave 1 added coverage: `launch-entry/ordinary-full-option-refusals` (passes on current code; Full admission run still required). Earlier: RP60 independently verified the TB64 forwarding change and original-mode controls. DB106 owns the matching session-side implementation and review. Preserve omitted behavior, existing route and explicit refusal boundaries. Audit: no test of the option refusals (malformed, repeated, wrong mode, wrong command, omitted) was found.
