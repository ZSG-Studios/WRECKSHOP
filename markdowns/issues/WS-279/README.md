# WS-279 — Simplify the creator SDK movement starter

[Issue register](../../issues.md)

**Stage** Stage 2

**State** Awaiting prerequisite

**Owner** Creator SDK, with independent authoring and worker verification

**Next** After STAGE-1 COMPLETE and explicit user resume, freeze all nine SDK-FOUNDATION starter cases and their independent expected results before implementation.

## Finding

The [planned creator API](../../plan/creator-api.md#start-with-movement) calls for a first movement exercise that opens directly on an idiomatic gameplay rule. The current [nine language references](../../../sdk/languages/README.md) are conformance fixtures with language-specific bridges, build wiring and runtime details. A separate creator starter should make one editable movement handler the obvious place to work, with a small default project and minimal boilerplate.

## Repair and review

The creator default is a high-level API with one typed, editable gameplay handler and SDK-managed bindings and packaging. Keep a low-level interface for explicit control of the same versioned ABI v2 contract through named, checked request and reply fields. The two levels must give equivalent results for the same inputs. Human readability and unaided usability govern both designs. Publish one shared entry point, type and units reference, examples and corrective diagnostics that an assistant can also find without private context. Human review and AI parity are separate acceptance checks. SDK owns the starter layout, default configuration, bridge and build scripts, packaging and CLI wiring. The creator changes the gameplay rule in the chosen language. Keep the original fixture sources unchanged as reference cases. [WS-008](../WS-008/README.md) and [WS-013](../WS-013/README.md) remain closed at their documentation and guidance scope. No creator SDK implementation is authorized in Stage 1.

## Verification

Follow [SDK-FOUNDATION](../../plan/sdk-tests.md#sdk-foundation) after the stage release. Require a new-to-the-starter author, a separately built starter, exact edited-source and loaded-payload identities, and independent contact and quiet-step worker checks in each of the nine languages. Retain the incorrect contact-rule result, confirm the diagnostic points to the editable handler and verify the corrected rebuild. A worker reply does not establish packaged player installation or live gameplay.

## History

- 2027-01-01 · Recorded the single deferred SDK foundation intake. No implementation, test or Stage 2 start.
- 2027-01-01 · User confirmed both API levels, language-native idioms, explicit units and independently demonstrated equivalence.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
