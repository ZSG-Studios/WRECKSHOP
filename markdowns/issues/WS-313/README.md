# WS-313 — Retain Full-data helper cleanup custody and failure evidence

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Pending live verification
**Owner** Daybreak Lead
**Next** MAIN must release reviewed joined production Lua/native Full verification and the required full suite on current inputs. Keep the original transaction untouched until exact qualified terminal, original EOF/drain, close and custody evidence permits its separately authorized disposition.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

Full3 original `B8A99907-AB90-4B54-873F-73BE17FDBC06` failed during a role barrier. Provider cleanup separately retained Full-data as unresolved. Private connection cleanup returned and role jobs were empty after disposal, but the separately owned Full-data helper has no retained terminal/flush/drain/close result sufficient to discharge its guard. The exact abort predicate that failed is Unknown.

## Repair and review

Lead integrated the independently reviewed ownership correction in `full_io.lua`, SHA-256 `E2061CE3C0332397B70A61834801110AF3765C6973276728D5BE94352FB60880`, retaining terminal-drain helper `73361B85CBEDB7F241F7E1E9177A625306503F846DD8654CC5B051AEA4E509C3`. Read, write, transport and close uncertainty remain sticky; failed cleanup retains the original buffers, handles and owner. Cooperative request-writer EOF is restricted to acknowledged idle boundaries. The original total 2000 ms allowance remains unchanged, including its bounded cooperative subdivision. Fixed cleanup reporting preserves the primary failure and exports no raw request, result or exception. Signed repair and independent source-review phases are complete. See [Repair](repair.md) and [Review](review.md).

## Verification

The offline production-method ownership case passed 1/1 in `0C311B07-9D3A-40F4-8DC2-429C75F6EF76`, master SHA-256 `E9656761CCC275AAEA3E9E528FD3634B48A274D9D1F1BE2633F1C59A43014968`, with 186 matching source rows. This exercises Lua ownership decisions through isolated fixture I/O; it proves no actual Windows terminal or pipe behavior.

Separate isolated native-helper normal acknowledgement/drain run `637A2112-7390-49D4-8A64-40D5CD797825` and ready-before-submit EOF run `B32DFD5F-5F6D-4AD4-8A17-6A8418C6EDC4` each passed 1/1 with 196 matching source rows. They bind helper `2F0F32F87BBDA5B23281539B7357C697E224C07E11FFFE8E50248EF15BE074C0`. Their qualified terminal codes were 0 and 40 respectively, followed by both original EOFs, confirmed child/endpoint closure and closed isolated fixture custody. A qualified nonzero disposal is not a successful normal Full result.

Signed verification records these scoped results only. Joined production Lua/native verification and the required full suite remain pending. None of these new runs settles the failed Full3 transaction: its exact old abort predicate, terminal/flush/drain and close/custody disposition remain Unknown. Retain ownership on missing or unqualified evidence; process absence, role job-empty and connection cleanup cannot substitute. Earlier interrupted and setup-failed controls remain preserved. See [Verification](verification.md).

## History

- 2027-01-01 UTC · MAIN L120 assigned the Warden-routed Full-data issue and four public pages to Lead after L115 independent review. Unaffected resources returned separately; unresolved originals remain untouched.
- 2027-01-01 UTC · Reviewed E2061CE3 ownership correction integrated; repair FINISH returned `AB2EBE3F69A35C86B119B9327D21D378F11DC079E11FD4E788098A7D550E4036`. Daybreak Evidence completed independent source review. QA Release verification FINISH returned `FC9D1A7031470B5942BB49D2BEF566D2035612B4DACF7C29AD02AF31FD9790D4`, original terminal SHA-256 `3E1B39989834E9D1E33D8A2B04A7D9983C128990AB37973B8260DDA351057BFB`, zero/drained/no new windows or stop. MAIN L208 assigned this overview update. The issue stays open for joined execution, full-suite proof and original custody.
