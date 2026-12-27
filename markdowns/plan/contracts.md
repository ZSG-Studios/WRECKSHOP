# Publishing and using gameplay APIs

[Creator SDK](creator-api.md) · [Wasm C ABI](abi.md) · [Package resolution](packages.md#resolution-and-permissions) · [Composition tests](sdk-tests.md#composition-and-compatibility)

This is a proposed creator workflow. The current movement v2 examples do
not implement service calls. A game, mode or addon can define a service
entirely in Wasm. For example, the game decides which items can be reserved.
The platform supplies snapshots, queued work, commits and replication.
Adding a recipe or publishing a new inventory API requires no changes to
Bevy, a vendor library or the native loader.

## Share a contract

1. **Describe the API.** Publish a declarative schema with a publisher-qualified
   ID, version and stable member IDs. Specify the realm, field types, bounds,
   units, read freshness, errors and event audience using the existing
   [contract records](runtime.md#public-gameplay-contracts). A game, mode
   and addon use the same manifest declarations to provide or require it.
2. **Build independently.** Export a reference-only package containing the
   schema, documentation and test vectors. Another author can import it
   from a local file without installing the provider. Lock its exact version,
   digest, transitive references and SDK generator for offline builds.
   Generate idiomatic provider handlers, consumer calls and event types from
   that one definition. Check both sides against the same vectors.
3. **Wire the session.** Resolve required providers by contract, compatible
   version, selected profile and realm. Reject required startup cycles.
   Bind each selected slot to a live owner and generation before starting
   gameplay. Metadata alone cannot answer calls. Identify the importing
   package, field, expected version and realm, available candidates and
   remedy on failure. A missing required provider blocks activation. An
   optional import reports `unavailable` and leaves independent features usable.

Use the existing resolver and versioned public Wasm C ABI for dispatch.
Keep each guest in its own store. No guest links to another guest's memory
or exports. No second registry or per-service native ABI is needed.
Apply the [service admission and authority rules](service-boundary.md#admission-and-authority)
to every hop. Only a [missing engine primitive](creator-api.md#reviewing-a-missing-operation)
needs native implementation.

### Rights to a contract

Declare a separate right for each use: call an operation, attach to an object,
read or write a field, send or receive a message, run a check, and add a
modifier. Holding one never implies another. Holding a contract gives no right
to a particular player or object.

A provider with an empty export list contributes nothing. Report that
separately from a game closed to outside addons and from a missing provider.
Under PLAY-03 grant each right alone and refuse the other uses, then check the
three reports name different causes.

### Publish values for others to read

A declared read returns a value its provider published earlier. It never
runs provider code. The planned publish operation works the same in every
language.

- **Publish.** The provider submits typed values by contract member and key,
  or removes a key, in the same transaction group as the effect they
  describe. The first publication supplies the complete set for that
  generation. Later ones change only the named keys. A rejected effect
  publishes nothing.
- **Stamp.** The host records the commit tick and a revision that only rises
  for that key. A guest supplies neither. An unchanged value keeps its revision.
- **See it.** A value committed at tick N appears in read views prepared for
  N+1. All values from one commit appear together and stay fixed for that view.
- **Before a value exists.** Return `unavailable` with no live provider,
  `pending` before its first complete set and `absent` when the set lacks
  the key. A key outside the reader's audience returns `denied`, the same as
  any other key that reader may not probe. Never return zero for any of these. Codes have the
  [shared meanings](abi.md#outcome-codes).
- **Limit it.** Declare maximum keys, bytes and changes per tick. Refuse an
  excess publication whole as `exhausted`. Filter by the declared audience
  before a reader or client receives anything.
- **Replace or restore.** Retire the old provider's set with its generation.
  Readers get `pending` until the new owner publishes from its declared
  records. Continue each key's revision so an old value cannot look new.
- **On clients.** A client provider publishes from confirmed replicated
  state and keeps the server's tick and revision. A predicted value is
  separately typed and never satisfies a confirmed read.

Shared defines the operation, Server commits it and Networking replicates it.
Under PLAY-03 read before the first set, for a missing key, in the commit tick
and one tick later. Reject an effect with a publication attached, then replace
the provider. Compare every status, value, tick and revision with a list
written beforehand, and count zero provider calls caused by reads.

## Reserve ingredients

Proposed signatures below omit publisher prefixes. The game provides
`inventory`, a crafting addon provides `crafting`, and an independent HUD
addon reads confirmed stock and observes changes.

```text
inventory v1   server  read     stock(ItemId) -> Stock { available: u32, revision: Revision } | pending | absent
inventory v1   server  command  reserve(ItemId, count: u32, Revision) -> Pending<Reservation>
crafting  v1   server  command  prepare(RecipeId) -> Pending<Reservation>
crafting  v1   client  read     confirmed_stock(ItemId) -> Stock | pending | absent
crafting  v1   client  event    item_changed(ItemId, available: u32, Revision)
```

**Proposed manifest declarations.** Each row describes one part and its
imports in a single realm. These are schema examples. The
[manifest schema](packages.md#manifest-schema) will fix the key names before
the stage 2 trials. The game root selects the parts and binds one provider per
contract and realm. Each part declares only its own dependencies.

| Part | Realm | Provides | Requires | Optional import |
| --- | --- | --- | --- | --- |
| Rust game inventory | server | `inventory v1` | — | — |
| C# crafting | server | `crafting v1` | `inventory v1` | — |
| Rust game round controller | server | — | `crafting v1` | — |
| AssemblyScript workbench | server | — | `crafting v1` | — |
| C# crafting | client | `crafting v1` | — | — |
| Luau HUD | client | — | — | `crafting v1` read and event |

Start inventory first, then server crafting. The round controller and
workbench can now start in either order. Only the round controller imports
crafting on behalf of the game. Inventory can start independently. Replies
complete existing requests without adding reverse startup dependencies.
If the optional read or event is unavailable, omit the stock panel and keep the other HUD panels usable.

Proposed Rust in the game's round controller calls the addon.

```rust
let pending = crafting.prepare(recipe)?;
round.track(pending.id());
```

Proposed C# in the crafting guest calls the game's API. This example
reserves one ingredient type. It does not award a finished item.

```csharp
Pending<Reservation> Prepare(RecipeId recipe)
{
    var need = recipes.Ingredient(recipe);
    if (!inventory.Stock(need.Item).TryGet(out var stock))
        return Refuse<Reservation>(Reason.StockNotReady);
    return inventory.Reserve(need.Item, need.Count, stock.Revision);
}
```

`Stock` reads the [published value](#publish-values-for-others-to-read), an
immutable, tick-stamped view, without invoking game code. With no value yet,
`Prepare` refuses with its own reason instead of assuming zero.
`Reserve` queues a child request and returns immediately. The SDK correlates
its result to `Prepare`. Neither guest blocks or synchronously reenters the
other. Bound request chains and reject a dependency on an outstanding
ancestor. The inventory handler proposes a reservation against the observed
quantity and revision. The host rechecks the revision at commit.
A stale revision or insufficient stock returns a typed refusal without a change.

**Addon to addon.** An AssemblyScript workbench guest on the server imports
the same `crafting v1` reference as the Rust game. On a workbench action
it queues `prepare(recipe)` on the C# addon and records the returned
request ID against the job. In a later invocation it matches the typed
completion to that job. A reservation starts the job once. A refusal leaves
it idle and reports the reason. Run this exchange with the HUD absent.
The workbench must receive its own reply without observing an event.

**Client stock view.** A local import never sends a network request. A client
action follows the gameplay input path to the server. The server replicates
the committed count and revision to the intended audience. The crafting
client exposes that confirmed snapshot locally and emits `item_changed`
for subsequent confirmed changes. The server caller completes its job from
the typed reply regardless of when the HUD updates.

On mount, subscribe through the generated binding before reading
`confirmed_stock`. Buffer changes during the read. If the baseline is
pending or the bounded buffer overflows, refresh from the next confirmed view. Initialize
the count and revision silently, then process buffered and live events
in delivery order. For each item in the current audience, apply only a
strictly newer revision. Each payload carries the full count. On reconnect,
audience change or provider replacement, retire the old subscription and
buffer, clear the view and repeat against the new binding. Ignore callbacks
from retired generations. Neither baseline reads nor replay produce cues.

## Failure and replacement

Propagate cancellation to pending child work. Report cancellation only
when the reservation cannot commit. If commit wins, return the recorded
result. A caller timeout ends the wait. Reconcile by original request ID
through the [receipt rules](packages.md#saves-and-services). Record delivery
tick, order and outcome for [replay](runtime.md#guest-observations-and-delayed-work).

Change providers at a normal activation boundary. Settle or reconcile
outstanding work, retire subscriptions and reject stale completions.
Resolve the new owner before resubscribing. Never forward an old request
to a replacement as a new reservation.

## Acceptance

Extend PLAY-03 and PLAY-04 with the packaged Rust game, C# crafting addon,
AssemblyScript workbench and Luau HUD in editor play and networked packaged play.
Apply the [inventory acceptance cases](service-boundary.md#inventory-acceptance-cases),
each under the check named in its row. Retry after host transfer closes under
PLAY-05 and never holds PLAY-03 or PLAY-04 open.
Build consumers offline from references alone. Verify the startup order
above with shuffled discovery. Test missing inventory, wrong realm,
incompatible version, missing optional events and an absent HUD.

**Cycle control.** In a separate fixture add a required server import of
`crafting v1` to the inventory part. Keep crafting’s required `inventory v1`
import. Reject activation before either handler starts and identify both
parts in the cycle. Remove the extra import and verify normal startup.

**HUD recovery.** Reserve before mounting the HUD. Mount at count 2,
revision 7, then reconnect with no intervening change. Both initial reads
must show 2 without an event or cue. Deliver revision 6, then revision 8
with count 1 twice. Require one update to 1 and no regression or repeated
cue. Repeat with revision 8 arriving during the initial read and with
the second author's compatible crafting provider.

With the HUD enabled, race the game and workbench for the last unit.
Lose the winning reply and retry. Require one reservation,
one terminal result per request and one HUD change. Repeat cancellation
before and after commit and replay with reversed worker completion order.
Verify the recorded delivery order and state remain unchanged.

Swap in a second author's compatible crafting provider without rebuilding consumers.
Compare consumer digests and results. Reuse the unchanged crafting and HUD
packages in a second game providing the same inventory contract. Follow
[SDK composition tests](sdk-tests.md#composition-and-compatibility) for each language.
This composition adds no all-pairs language matrix.
