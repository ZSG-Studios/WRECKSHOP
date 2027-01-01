# Repair

[Overview](README.md)

## Public patch and source references

Public immutable maintenance reference: local revision ba3ed5fd, as documented in [Upstream changes](../../upstreams.md). Repo-relative affected files: engine/lightyear/crates/connection/netcode/src/server.rs and engine/lightyear/crates/connection/netcode/src/token.rs. Applied state: existing documented local correction; accepted revised repair content SHA-256 34D80F6A76007389FB7204D58A4D1624BCC45E9BDCE8B27862F7941062DABFA0 supersedes 6E43EDF0. Exact per-file historical preimage/postimage and current combined integration pin are Unknown. Rationale: keep the answer on the intended link while preserving existing packet/client behavior. Use the existing immutable source reference for review; no protection-internal diff or duplicate dependency source is published. Source review is not the missing matching functional proof.

2027-01-01: Added source/application references from the retained scoped disposition. This documentation update changes no implementation and grants no new proof. The original correction, review and dated evidence remain below.

## Recorded correction and scope

Daybreak accepted the revised existing matching-link maintenance repair by source reading. Accepted repair SHA-256: 34D80F6A76007389FB7204D58A4D1624BCC45E9BDCE8B27862F7941062DABFA0, superseding 6E43EDF0 and the tentative first-sender alternative. The current upstream guide documents local patch ba3ed5fd and its matching-link retirement criterion. Networking owns final integration; Daybreak owns its existing review. Final combined implementation digest: Unknown. Refresh only affected source/setup review when final combined bytes differ; do not revive the superseded design.

## Dated source record

- 2027-01-01: Migrated the preserved public register intake into this dedicated page. No new execution or closure. Earlier intake dates and evidence identities remain below. Where not stated, the original finding date is Unknown.

### Preserved prior intake

| ID | Original finding | Owner | Prior progress and requirements |
| --- | --- | --- | --- |
| WS-261 | netcode accepts the first valid connection answer, so a copied answer that arrives before the client's own is accepted. MAIN read the cause: `netcode/src/server.rs` lines 69-73 return true for every known token and lines 64-78 keep one entry, so `ConnectTokenInUse` is unreachable. Daybreak's assessment (`Daybreak.md`, "WS-261"): the attacker must read the client's packets and can only block a join, not forge input or read data. Found beside WS-253. | Networking, with Daybreak review | Opened 31 Dec (MAIN), linked to WS-253. MAIN: stays open; does not block Stage One acceptance (loopback or operator-named LAN address only). Trigger: repaired and proved before any hosting beyond development. |

## G2C functional reconciliation

2027-01-01 G2C closed-original reconciliation: native-rust-server completed 196/196 on original C66C272E-8A46-44E1-82DC-1E6E41AD0F38. Native and outer signed exits were zero, streams drained; carrier finished 13:05:24.5712223 UTC and original owner released 13:06:36.7525044 UTC. Master result SHA-256 4BFA0B223981BF92EEBA400C0ABC46CF308702BA7FE2011D38825C2FF092C687. Original server harness SHA-256 A061E5E9C9D56AA806A8B7CFA0CF961C3A8F8CF886797BE142096C39A62D159F. This reconciliation reuses the closed original and starts no new check.

The non-diagnostic native-rust-server/a-copied-request-never-moves-the-connection leaf passed. Leaf receipt SHA-256 58A089617F50BE9F23F9A9CD499F0FD16EAD6825D3D3211CAA387DAB7D36F482; source game/shared/networking/cases/connection/a_copied_request_never_moves_the_connection.rs SHA-256 A4908DAE23544DD0BF6AA90B12CB75B6DDAD97E19EDEF4085AD118032713E838; declaration game/shared/networking/connection.rs SHA-256 3A2EF82D1B80E3DB0711A4CC1D13512E08C61AAC4825D5CD230A78ABF2C45F1F. Both current source hashes matched the original leaf. This replaces the prior Unknown result for this particular registered functional selector, not every combined WS-261 obligation. Final matching-link dependency/source join, applicable ordinary functional controls and approved token-test proof remain with Networking and Daybreak existing review. Their complete issue-specific closure is Unknown here. The accepted revised maintenance repair and existing development-only nonblocking disposition remain unchanged. A suite total or a copied-request leaf alone does not newly authorize hosting beyond development.

Review scope: Daybreak independently read the closed owner release and exact passed leaf, checked its retained receipt hash and compared current public source/declaration hashes. No new security analysis, functional execution or independent issue closure was performed. Changed affected source or dependency bytes require only their applicable proof join to be refreshed; unrelated matching evidence remains retained.
