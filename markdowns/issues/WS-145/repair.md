# Repair

[Overview](README.md)

D-29 separates FullDisplay from AddonDenial. Preserve true third-contact owner and body. FullDisplay binds A presentation with B masked. AddonDenial refuses the cue and replay and later checks restored A/B state. The prepared intake control belongs on the ordinary review-option path.

## Source changes and identities

Applied viewer postimage `39AE3F1A` checks the original B owner on existing physical edges; the registered fixture `1A53751C` drives independently wrong count, body and owner. The withdrawn weaker viewer logic did not bind the owner at the same edge. AddonDenial remains separate. Before adoption the option intake fixture was at `24B50A07`: the proposed addition exercises the two directions of each incomplete review pair and their mixed combination against the existing option checker. That focused fixture addition had no passing registered receipt at the time of review. No raw proposal is mirrored here.

Public source readback:

- `tools/pipeline/domains/gameplay/session/viewer_contact.lua` at `39AE3F1AAA0B4C8E72ABFEBCD4618E7C0B5C5AADF9A5E3C6AE9533F2C020B645`.
- `tools/pipeline/domains/gameplay/session/denial.lua` at `DCA814EF2B8FF597441876C652CC1EBF597FEF299DDA67695D77FC6B0FDDBE0F`.
- `tools/tests/suites/gameplay-d29/denial_readers.lua` at `1A53751C41F84487522EA349F9C21538A1993120DF88AFBF00FF58262928CB8D`.
- `tools/pipeline/core/command_options.lua` at `ADD5BC62B3C4A526E55DBEDFB3BE0B7E7BE3DC81D357A846AD2E15B9A05140E2`.
- `tools/tests/suites/launch-entry/cases/ordinary-full-option-refusals.lua` at `24B50A07D5EF5011D86587502D56D6C20668C055929040437FF93AC9B643A1FE`.

## Focused option-intake candidate

The existing registered source is `tools/tests/suites/launch-entry/cases/ordinary-full-option-refusals.lua` (before `24B50A07D5EF5011D86587502D56D6C20668C055929040437FF93AC9B643A1FE`, candidate `8837C1A12CE01F25E0B94D592CE61556CF3BCD64E9BB041CCD1F76E0FDFA3F98`). The candidate inserts one block after the existing route refusal and before the existing admission-selector checks. It checks three permitted forms: no review options, a complete FullDisplay pair, and a complete AddonDenial pair. It refuses path-only and digest-only inputs for each option pair and refuses both complete pairs supplied together. All calls reach `check_live` with the same existing test context and a synthetic log-directory argument. The change touches only the fixture, preserves the existing checks and requires no new registration, runner or production route. The prepared candidate was subsequently installed as recorded below.

## Fixture adoption

2027-01-01 14:15:06 UTC — MAIN released the fixture after the closed G2D B22 original 9872E782 handed back. The prior fixture passed as selection 8 on 24B50A07 (leaf 9B17B2BC); the overall B22 terminal was nonzero. That original is retained for its previous assertion set. It cannot cover the added refusal cases.

Installed source matches 8837C1A12CE01F25E0B94D592CE61556CF3BCD64E9BB041CCD1F76E0FDFA3F98. Removing the single inserted live-normalize test block recovers the original fixture exactly. The production option checker remains at ADD5BC62 and no runner, descriptor or selector changed. The installed fixture still needs the separately released registered check with all three permitted forms and five specific refusals. No test ran during adoption.
