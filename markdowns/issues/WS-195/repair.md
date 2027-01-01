# Repair

[Overview](README.md)

Native Guests corrected strict rotation readback so a missing optional `listOnly` field defaults to false. Rotation still validates the existing records and preserves their archived copies.

### Applied script change

Native Guests deployed operator source `1E3CA8D9862BC64D06AB025D956C735F9F861BDD453E7FAD542D318000D72E14` for the successful Windows retry. The corrected readback checks for the optional field before accessing it. The retention outcomes are ordinary for an absent field or `false`, listed for `true`, and refusal for an explicitly present non-boolean value. This avoids a strict-mode exception while preserving invalid-input handling.

The change was in an operating script. Public repository-relative script path, exact original script identity and public diff: Unknown. `EC641532` identifies the original refusal, not a source revision.
