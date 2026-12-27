# Boundaries between gameplay services

[Creator contracts](contracts.md) · [Wasm C ABI](abi.md) · [Permissions](packages.md#resolution-and-permissions) · [Receipts and recovery](packages.md#saves-and-services) · [Acceptance](acceptance.md)

**Planning requirements, not runtime certification.** A game, mode and addon
can offer each other typed APIs through the host. Safe use depends on the
checks below and their evidence. The current movement fixture does not
qualify cross-package calls. Wasm alone does not secure the application.

## What Wasm supplies

WebAssembly provides a sandbox with controlled external access; the embedding
still defines its security policies. Wasmtime implements instance memory
isolation and exposes host-defined state through its embedding API. These
properties do not decide which player may reserve an item or which addon may
see it. WRECKSHOP must enforce those decisions at every effect boundary.
[WebAssembly security](https://webassembly.org/docs/security/),
[Wasmtime security](https://docs.wasmtime.dev/security.html)

Keep separate stores, private mutable state, grants and accounting for each
package owner and execution realm. Wasmtime items belong to their originating
store. A published service member is a schema operation routed by the host,
never a shared Wasm function, memory, native pointer or Bevy object. Preserve
qualified worker separation wherever access or private-data boundaries differ.
[Wasmtime Store ownership](https://docs.wasmtime.dev/api/wasmtime/struct.Store.html#cross-store-usage-of-items)

Give guests no general URL operation. No guest names a URL, host address or
socket. Platform services own network access and offer only declared, typed
operations. Admit no third-party content until
[ISO-01](acceptance.md#wreckshop-checks) passes for worker containment.

## Admission and authority

- Declare publisher-qualified typed exports and imports, versions, realm,
  bounds, effect, audience and required rights. Bind the selected provider
  and generation through the existing resolver. Required mismatches block
  activation; an absent optional service reports `unavailable`.
- The host binds the authenticated acting player, calling package, parent
  request, world, realm, provider, policy revision and deadline. Keep this
  provenance through every child request. A guest cannot replace the actor
  or acquire authority from a package name or caller-supplied field.
- Separate permission to invoke an export from the provider's authority over
  its own resources. An approved inventory service can reserve its own stock
  for an eligible caller without giving that caller direct storage writes.
  The provider implements the declared gameplay rules; the host validates
  provenance, effective grants, current revisions and proposed effects.
- Deliberate delegation requires the relevant authority's explicit grant for
  the recipient, operation, resource, actor scope, realm and lifetime. Bound
  further delegation by that grant. Ordinary forwarding only narrows carried
  caller rights; it never acquires the provider's unrelated privileges.
  A service invocation is not permission to copy its grants to another call.
- The resource authority rechecks current actor eligibility, ownership,
  reservations and revisions at effect time. The host also checks current
  package ceilings, server restrictions, required guards and provider identity.
  A previous read, handler approval or dependency declaration grants no write.
- Return only declared, audience-filtered values and scoped opaque results.
  A reservation ID permits its declared follow-up operations, not inventory
  enumeration or arbitrary edits. Recheck disclosure when delivering a result.
  Keep private state and sensitive details out of events and errors.

The same rules apply to first-party packages. Optional creator editor tools
use a distinct, locally enabled authoring scope over the common Wasm exchange.
Their document operations confer no gameplay or server authority. Keep
native integration in the built-in host and authoring operations absent from
player builds. A gameplay service cannot activate a developer tool.

## Work, completion and lifecycle

Queue typed calls asynchronously. Bound payloads, results, memory, call depth,
fan-out, outstanding requests and total work per owner and across the session.
Charge caused host and child work; refusal retains consumed cost. Reject a
wait on an outstanding ancestor. No guest holds another store's borrowed
view or blocks the simulation while a service runs. Use independent host-work
deadlines, cancellation and worker supervision alongside Wasm metering.
[Wasmtime interruption mechanisms](https://docs.wasmtime.dev/examples-interrupting-wasm.html)

Give each reservation a scoped request identity, expected stock revision,
bounded quantity and expiry. Validate the whole logical effect before commit.
Order competing requests by the declared deterministic transaction order.
Record the accepted tick, policy and outcome for replay; a timeout is not a
reproducible proof of failure. Stage no irreversible child effect in a parent
transaction that still requires another decision.

Cancellation propagates to pending children. Report cancellation only after
confirming that the effect cannot commit. If commit won, reconcile the original
receipt and return its permitted result. A lost reply or expired wait leaves
the outcome unresolved. Query that request rather than issuing the same
intent with a new ID. Retain receipt identity and a stale-ID rejection floor
through pruning, restart and supported host transfer. Notifications observe
commits and cannot repeat them. Report each result with the shared
[outcome codes](abi.md#outcome-codes).

Revocation stops new and queued unauthorized work; delivery and commit use
current rights. Disable, replacement, disconnect and reload retire instance
and subscription generations. Settle or reconcile outstanding effects before
activation changes. Never replay an old reservation as a new request to a
replacement provider. Required service loss closes dependent work safely;
unrelated permitted work continues. Release abandoned reservations through
the owning authority's declared expiry or cancellation rules.

## Inventory acceptance cases

Each case closes under the check in its row, within the existing acceptance
IDs. Use independently built game inventory, crafting and HUD guests through
their public contracts in preview and packaged sessions. Exercise all
supported language and platform paths as they qualify. Observe authorized
receipts, revisions, events and public counts. No privileged test hook or
direct database mutation is needed.

| Case | Check | Required observation |
| --- | --- | --- |
| Permitted reservation | PLAY-03 | With two available items and permission for one, reserve one. One receipt and one committed revision leave one available. The scoped result reaches the intended caller. |
| Deliberate service authority | PLAY-03 | A caller allowed to reserve but denied direct inventory writes succeeds through the declared service. An unrelated edit remains denied; private inventory state is undisclosed. |
| Narrow delegation | PLAY-03 | An explicitly granted one-item scope succeeds for its recipient. A different recipient, resource, realm or greater quantity is refused without additional effects. |
| Player and resource rights | PLAY-03 | Reserve an owned or explicitly shared resource successfully. Refuse the equivalent request for another player's unshared resource. |
| Contention | PLAY-04 | Two eligible requests compete for the final item. The declared order yields one reservation and one refusal, with no negative stock. |
| Current authorization | PLAY-04 | An unchanged grant succeeds. Revoke it through normal authorized administration before delivery or commit; pending work has no unauthorized effect or disclosure. |
| Version and lifecycle | PLAY-03 | A compatible live provider works. Required mismatch blocks activation; missing optional support leaves independent work usable. Replacement retires old results and subscriptions. |
| Bounded work | PLAY-04 | A declared in-budget request completes. An oversized or expired uncommitted request is refused with no partial reservation; an unrelated valid caller still progresses. |
| Cancellation race | PLAY-04 | Cancel before commitment and observe zero reservation. For a committed reservation, cancellation or a lost reply reconciles to the original outcome without a second reservation. |
| Retry and recovery | PLAY-04 | Retry the original ID after delay, receipt pruning and restart. Return an authorized known result or stale/unresolved status, with no repeated effect. |
| Retry after host transfer | PLAY-05 | Retry the original ID under each [listen-host policy](packages.md#hosting-and-community) that transfers authority, including after receipt pruning. Return an authorized known result or stale/unresolved status, with no repeated effect. |
| Gameplay realm separation | PLAY-03 | Gameplay guests cannot invoke authoring operations or activate tools. |
| Authoring realm separation | TOOL-02 | Approved authoring operations work in the enabled editor scope. Tools cannot turn editor grants into server inventory rights. |

Daybreak owns defensive review with the service, SDK and runtime owners.
Record expected and observed outcomes, policy scope, artifacts, limits and
remaining gaps. These official references explain runtime mechanisms; the
routing and authorization rules above are WRECKSHOP design requirements,
not guarantees supplied by those sources. Recheck against the pinned runtime
when implementing. All service safety and platform assurance remain pending.
