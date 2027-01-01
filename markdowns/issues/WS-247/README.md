# WS-247 — Upstream docs and linker comments drifted

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Engine, with each file's lead

**Closed UTC** 2027-01-01

**Archive UTC** 2027-01-01

## Finding

The upstream guide understated completed checks. The Cargo linker comment, C# header and packer comments, Wasm and audit guides, and Foundry Bevy README described outdated files, limits or verification states.

## Repair and review

File owners corrected the upstream and Foundry guides. Engine updated the Wasm guide for the four recorded SDK 35.0 guest passes and the audit guide for the one-page, 64 KiB direct fixture memory limit. The .NET header and packer edits matched reviewed drafts `43E03602` and `B877690C`, and the libraries guide already had accepted wording. The final change was the Cargo linker comment in `128a43fb`. The linker flags stayed unchanged.

## Verification

The original Windows layout batch `9CD8DD91` passed 24/24 on `dca92ed0`. The checkout-inventory receipt `B8142B93`, master `1148B663` and signed terminal `7FD15C90` joined at exit zero. The checkout-inventory check bound reviewed config `D8837CE7` to Git blob `7990d4a8` in both HEAD and the worktree. An independent Engine reviewer matched all 24 IDs and input pins. This verifies the final documentation and checkout-inventory correction. Changed pinned text requires review on the affected bytes.

## History

- 2026-12-31. Initial guide corrections were partial. Pinned text changes were coordinated with file owners and the linker comment waited for an authorized commit.
- 2027-01-01. The committed comment and ordinary Windows checkout-inventory evidence satisfied the final condition. Warden recorded closure at 08:47 UTC.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
