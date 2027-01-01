# Repair

[Overview](README.md)

DB122 added four data-only cases across seven public snapshots using the unchanged DB121 observer. The controls included a complete observation, cancelled copies, a missing terminal and reversed original endpoints. MAIN independently read back the result.

## Source changes

DB122 changed only the focused synthetic inputs and assertions. The checked DB121 source patch C9CA9A69 and process/session postimages 36BE11CC and 4C452107 were unchanged. The historical focused check script was C063AB88, with frozen input manifest 114CCD56 and result 6E2717D8. There was no product source adoption in DB122. A public repo-relative path for that temporary check script is unknown.

## History

- 2026-12-29 07:35:51.142 UTC — EV71 reported the missing controls.
- 2026-12-29 07:38:26 UTC — MAIN independently read back the result. The focused verdict took 87.995 seconds and handoff took 111.330 seconds.
- 2026-12-29 07:39:04 UTC — Scoped refusal-coverage closure recorded.
