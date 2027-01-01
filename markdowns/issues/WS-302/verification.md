# Verification

[Overview](README.md)

2027-01-01 UTC. The Windows x64 staging command exited zero with both streams drained and no stop. The exact staged manifest and all 16 original files matched. The window observation was attributed to a pre-existing desktop process outside the stage process tree. Identity and pin capture did not start.

After independent review and fresh MAIN releases, verify that the replacement admits only the bound stage receipt with its established attribution. An unbound receipt, unexplained window observation, owned stop, failed exit or incomplete stream drain must refuse. Run the existing hidden identity and pin-capture commands against that same verified stage and preserve their native and outer receipts. This issue does not verify a live session.

## 2027-01-01 UTC · Scoped Windows verification

The isolated controls ran the exact reviewed receipt predicate. Eleven controls passed, with two accepted receipts and nine expected refusals. Acceptance covered the preserved stage receipt and an ordinary predecessor with an empty observation array. Refusals covered a changed stage receipt with an empty list, missing and malformed window arrays, a malformed window element, an unexplained window, an owned stop, a failed exit, incomplete stream drain and nonempty standard error. The original stage receipt and its standard error stream matched after the checks. The predicate terminal is 6A63A9FF.

Both corrected hidden consumers ran once against the original stage manifest B9F6F9B6. The identity terminal F569DAE8 exited zero with drained streams, empty standard error and no window or stop. It returned schema 1 at 60 Hz and protocol 36A3AF91. The pin-capture terminal 2C497F7C also exited zero with drained streams, empty standard error and no window or stop. It published adjacent pins A01DAEBD on source 6D2F33DE and the same ordinary role, helper and guest tuple. The original stage was not repeated. No live session started.