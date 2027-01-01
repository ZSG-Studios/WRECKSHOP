# Verification

[Overview](README.md)

2027-01-01 — G2C D29 11/11 includes the viewer refusal `C820E7E0`. Still due are both half-pairs for each option set and the mixed pair, then independent genuine FullDisplay and AddonDenial originals with proper cue/no-cue, matching role restoration and terminal evidence.

## Registered offline result still required

The closed G2C B/22 original (9C372AE9, master 158FFA5C) passed 13 earlier cases, failed one, and left 22 unstarted, including this selector. The unstarted ordinal and the absence of the assertions in its installed fixture are separately verified. Existing D29 reader passes retain fixture credit independently.

The subsequent G2D B/22 run `9872E782` passed this selector as selection 8. Selection receipt `FC8948CE` binds the pre-adoption fixture `24B50A07`, and leaf `9B17B2BC` records the case pass. The overall batch stopped with a nonzero result. The case pass covers the old assertions only.

2027-01-01 — Independently rehashed the adopted fixture at its registered source path and matched `8837C1A12CE01F25E0B94D592CE61556CF3BCD64E9BB041CCD1F76E0FDFA3F98`. The descriptor remains `86F8609D` and the production option checker remains `ADD5BC62`.

On a separate MAIN verification release, run the existing selector `launch-entry/ordinary-full-option-refusals` once. Require an original passing selection and case receipt bound to the adopted fixture, actual descriptor and option checker. The original assertions must still pass. Require all three accepted forms (no review options, complete FullDisplay pair, complete AddonDenial pair) and all five specific refusals:

- FullDisplay path only and digest only each refuse with `Missing or inapplicable --full-display-review-input-sha256`.
- AddonDenial path only and digest only each refuse with `Missing or inapplicable --review-input-sha256`.
- Both complete pairs refuse with `Cannot combine Full display and AddonDenial reviews`.

This readback started no test. The two separate closed FullDisplay and AddonDenial originals remain due.
