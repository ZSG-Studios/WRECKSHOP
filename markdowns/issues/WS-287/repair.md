# Repair

[Overview](README.md)

## 2027-01-01 · C24 integration

The [timing grader](../../../tools/pipeline/domains/rendering/native/src/timing.rs#L327) lost its unused wrapper and now takes `VerifiedSteadyPresentation` directly. The [paired reader](../../../tools/pipeline/domains/rendering/native/src/timing/presentation_pair.rs#L371) supplies that value after its existing checks. The grader’s former `None` branch had no reachable caller. CLI dispatch, thresholds, fixture descriptors and client code were preserved.

| Source | Before SHA-256 | After SHA-256 |
| --- | --- | --- |
| [timing.rs](../../../tools/pipeline/domains/rendering/native/src/timing.rs) | `EC20B137F7159AE53E3E9E981A1F8EFFC093C16E04A2965826041429F581D83C` | `DC7EFAFF57664F0E38E673ED85917FFDB189B7446DD5C9480944CDC2D5099079` |
| [presentation_pair.rs](../../../tools/pipeline/domains/rendering/native/src/timing/presentation_pair.rs) | `B23CBA4C92031BC3331F411406DC68687BEF954BB9A774F198DA5DC11FBF898E` | `D00ABAAC6713A918A7C129A2FF686286E7D2722C26F4538DFF6AA17E00613B97` |
