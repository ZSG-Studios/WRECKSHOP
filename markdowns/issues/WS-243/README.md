# WS-243 — Garage mechanic attribution missing

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Rendering & UI

**Closed UTC** 2026-12-31

**Archive UTC** 2026-12-31

## Finding

The third-party notices omitted the garage mechanic's MakeHuman assets, which its asset README identifies as CC0, and the GPL-2.0-or-later Rigify script embedded in its Blender file.

## Repair and review

Rendering added both attributions to the [third-party notices](../../../THIRD-PARTY-NOTICES.md) and linked the Rigify license text included with the [asset](../../../assets/characters/garage-mechanic/README.md). Addons & Experiences accepted the notice by source review.

## Verification

Warden matched the saved notice to the author's reviewed bytes, `5F7D23FD`. The review covered the notice text. The embedded script and MakeHuman pack were outside that inspection, and the CC0 identification relied on the asset README. Review attribution again if those inputs change.

## History

- 2026-12-31. Rendering's correction and the independent text review satisfied the closure criteria.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
