# WS-189 — Recognize shared registered fixture companions

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Engine Suites and Test Infrastructure

**Closed UTC** 2026-12-30

**Archive UTC** 2026-12-30

## Finding

The registered-sources check assumed one same-name Lua companion per JSON case. It rejected a legitimate stream-publication companion shared by five launch-entry descriptors. The first ordinary batch completed zero cases and left four selectors unstarted.

## Repair and review

The five manifest entries now declare the exact shared suite-local fixture. The layout check verifies its actual registered mapping, regular-file identity and ordinary ancestry, preserves same-name companion handling, and still rejects stray case files. The collector pins the shared fixture. Engine Suites delivered the layout correction with Test Infrastructure responsible for registration.

## Verification

Ordinary Windows L11 master `68AFFB37` completed 11 selections with signed zero exits. Warden matched each standalone selection. Layout selection 5 passed with the actual shared mapping and controls for missing files, linked ancestry, and unregistered stray files. The first failure `B5BC0164` remains original evidence.

## History

2026-12-30 — The first batch exposed the same-name assumption. The corrected mapping and L11 proof supported Warden closure that day.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
