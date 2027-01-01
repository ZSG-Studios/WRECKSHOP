# Repair

[Overview](README.md)

**2026-12-29** Limit the safe-name correction to the observed template names while leaving ownership, metadata and other filename checks in force.

## Patch and source record

**Historical applied patch.** The independently reviewed patch `273DEA23B31416FAF5571A673905106F87438E6DBE3AFD0481D1EC028063248F` changed `tools/windows/validation-lifecycle.ps1` from `9581E77D` to `3DCDA32D` and `tools/tests/validation-lifecycle.ps1` from `E2480B98` to `5EA7D3D4`. Voice applied both on 2026-12-29 before the registered synthetic proof. The filename exception is restricted to pinned Xmake Visual Studio template leaves with matching package and target metadata. The ordinary filename predicate still applies elsewhere. The exact pair is historical and may have been superseded.
