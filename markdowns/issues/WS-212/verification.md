# Verification

[Overview](README.md)

2026-12-31 — The focused installed-schema diagnostic passed first (`D428C743`, recorded prefix). The later ordinary server suite passed 194/194, including `protocol-diagnostic-covers-each-hosts-installed-schema` (`082F07D0`). It checked that the diagnostic used the installed Host schema and discriminated among matching, mismatched and inapplicable inputs.

The ordinary trial suite passed 98/98, including `server-refused-selection-ends-the-host`, master `46DE860BA3CBBFD05D71FBCC60F57D962A6E6064597B013B3A324E2CB4041ACD`. It checked a still-pending selection, a supplier error, and a refused binding. Both refusal paths returned an error and exited once. MAIN accepted the two ordinary originals. Paired live evidence remains separate.
