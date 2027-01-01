# MAIN dispatch handoff

[MAIN's scheduling procedure](../../../../markdowns/team.md#parallel-assignment)
owns the schedule. Use this adapter only in an active, authorized source
assignment turn after independent review and verification. Until then MAIN
matches manually. The Lua module never contacts chats, wakes workers, polls,
writes the queue, starts a test or grants permission.

## Missed checks

For a [bounded recovery review](../../../../markdowns/team.md#startup-and-missed-checks),
MAIN can supply `Review.MissedCheck` and `Review.RecoveryHistory` with the
existing schedule request. Use the verified role, thread, assignment and
revision pin, UTC seconds for the last pass, deadline and observation, and
the current authority and turn facts. The [synthetic recovery case](../../../tests/suites/workflow-scheduling/cases/dispatch-recovery.lua)
shows the fields. Keep the next full deadline independent of targeted checks.

`Result.Recovery` is advisory. A wake candidate requires a fresh check of
the live binding and permission. Before sending, reserve its key in the
existing handoff. Supply that history on every review, keyed by role,
assignment and last verified pass through the returned key. Any recorded
value suppresses another wake, including a denial. Only a matching dated
full result with a proof pin can confirm recovery. Preserve the gap even
after pickup. With no active turn, report the uncovered interval on return.

## Active MAIN turn

Use `xmake ws --inputs=<private-request.json> schedule` in the primary checkout.
Keep inputs and output private under the existing Stage One execution directory.
MAIN is the sole writer. Each update contains `Stage: 1`, `Revision`, `Parent`
and exactly one of `Review` or `Event`. For a reconciled first import only,
use revision zero, parent `initial`, `Fresh: true` and the complete verified
delivery history in `Review.Delivery.Ledger`. Include the cumulative
`Review.Events` array. Subsequent reviews omit Ledger and Previous.
Use the returned Revision and Parent for the next request. The coordinator
stores a numbered snapshot alongside MAIN's existing handoff before returning
`Result.Handoff.Ready`. It reads the current queue and roster directly.

After checking authority and current reservations, MAIN delivers only new
envelopes through the app. Submit each real observation below as an Event
request. On completion refresh claims and availability and submit the changed
Review immediately. A proposal clears the prior settled checkpoint. The
ledger and cumulative event history survive that change.

After interrupted output, use the same command to recover the checked
numbered history and parent links. For revision-only recovery, submit
`{"Stage":1,"Recover":true}` to obtain the current Revision and Parent.
For assignment recovery, scope the lookup to the exact target thread
in the saved ledger. A bare lookup requires exactly one recorded envelope
for that thread and at least one active slice in it. A supplied assignment
key is a prefix matched against every recorded envelope on the thread,
including ended envelopes. Return active slice locators only for a unique
matching envelope. Ambiguity, a conflicting binding, or a match with no
active slices stops lookup. Recovery writes no revision and offers no
messages or other threads' assignments.
The coordinator publishes completed snapshots from a sibling
`.pending` file. A leftover temporary file is retained evidence and
consumes no revision. Compare the returned pair with any retained receipt.
Check the latest snapshot against actual deliveries, pickups and releases. A consistent
chain alone cannot identify a missing tail. Reconcile discrepancies before
continuing. Never reconstruct a missing revision by resending.
The command does not start a chat. For authorized local helpers, delegate
in the parent turn and include their claims in the review without a chat send.

## Prepare one handoff per parent

Each ready slice reports `IntegrationOwner` from the actual writer allocation,
including after rematching. It is `false` for read-only work. The parent
combines results across slices. File release alone does not establish
integration. Confirm the installed change under the
[ownership rule](../../../../markdowns/team.md#integration-ownership).

Supply the usual [review](queue_handoff.lua) from the current checkout.
Omit `previous` after a restart or format change. Reconcile the same
schedule's claims and delivery history before resuming. Omit `Delivery`
for an advisory plan only. For delivery, MAIN supplies these facts.

| Record | Required facts |
| --- | --- |
| `review.Delivery` | `By = "MAIN"`, absolute `Root`, `Stage`, `BatchId`, `QueuePin`, `RosterPin` matching this review and `AuthorityPin` for the current user decision. Require explicit `ActiveTurn`, `Reconciled`, `Delegation` and `CrossChat` true. Only `Helpers = true` permits helper seats. |
| `Delivery.Targets[queueKey]` | Verify the exact project, role, current thread and permission independently. Record `Thread`, the observed turn before delivery in `BeforeTurn`, and `Verified = true`. The thread must match the current roster. Exclude Warden-reserved deliveries. |
| `Delivery.Ledger` | The full stage history saved with the schedule. Use an empty object only for a verified fresh start. Preserve every attempt. Rebuild missing history from real records before setting `Reconciled`. |
| Each work row's `Dispatch` | `By = "MAIN"`, `Approved = true`, `Reserved = true`, the exact `InputPin`, and text fields `Objective`, `Reviewer` and `Stop`. Bind `Record` to the recipient's assigned file, with a slice anchor when needed. Keep assignment prose in that file. Bind the revision and allowed outputs in the reviewed scope. Keep the reviewer independent. |

```lua
local api = import("queue_handoff", {rootdir = scheduling_dir, anonymous = true}).create(root)
local turn = api.turn(review, previous)
if turn.Reconcile or not turn.Handoff then return end
local ledger = turn.Handoff.Ledger
local envelopes = turn.Handoff.Ready
```

MAIN saves the entire returned ledger in the existing assignment record
**before** any delivery. Do not act on a failed save, stale copy or prior
proposal. Check current authorization, inputs and reservations immediately
before each app action. Keep the envelope's scope, prerequisites, output
paths and stop conditions in the assigned file. Use the owning issue folder
for issue facts. Each envelope points to one assigned file for its recipient.
Put all selected primary and helper slices for that recipient in that file,
including helper-only work. Use anchors in the same file to identify
individual slices when needed.

In the authorized active turn, notify the exact thread once using the
[short-wake format](../../../../markdowns/plan/delivery.md#short-wakes).
Resolve the proposed `Message` against the exact target thread and saved
ledger. The first envelope on a thread may use a bare `Read` or `Check`.
Each later wake includes the shortest envelope prefix that distinguishes it
from that thread's complete history, including envelopes that have ended.
Read the recipient's assigned file and any relevant slice anchors. Use the
plan's explicit locator form when a shorter reference is ambiguous, and
reconcile any conflicting binding before delivery. Apply the same process to direct-chat
and non-issue assignments. Record any blocker in `Held`, `Deferred` or
`Plan.Unmatched` with its next trigger.

## Apply real observations

Submit `api.observe_delivery(ledger, event)` once per envelope for an app
receipt or denial, using any one of its slices. Submit starts, missed
pickups, releases and completions per slice. Persist the returned
replacement before the next transition. A nil result means reconcile and keep the previous
record. Each event needs the `Envelope` pin, slice `Attempt`, `Id`,
`InputPin`, `Owner`, `Thread`, `State`, independently reviewed
`ProofPin` and `Verified = true`. The attempt binds the frozen work and
thread. MAIN must check the underlying records. A digest cannot do that.

| State | Evidence |
| --- | --- |
| READY | Created by intake. Persisted attempts cannot be offered again on restart. |
| SENT | App receipt with `DeliveryId`. One observation marks all slices in the same envelope sent together. |
| WORKING | Same `DeliveryId`, `NewTurn = true`, distinct `Turn`, separate proof of `Kind = "action"` or `"dated-handoff"` matching this slice. Confirm each helper's actual start separately. |
| RELEASED | After pickup and actual writer release, supply the matching `DeliveryId`, separate return evidence and `Released = true`. Retain the result evidence. This transition releases the writer and leaves `Review.Completed` unchanged. |
| COMPLETED | After recording `RELEASED`, submit the same `DeliveryId` and a `ProofPin` distinct from the send, pickup and release pins. Bind completion to the same ledger slice and supply its required issue and finding records. |
| MISSED | Require `NoStart = true` and `Released = true`. For an unsent message with multiple slices, supply `WholeEnvelope = true` and verified non-delivery and release of every slice. After a send, observe each slice separately with the matching `DeliveryId` and proof distinct from the receipt. Remove the released claims, refresh availability and replan. The missed route is excluded for each released slice. |
| DENIED | Preserve the actual denial and stop the entire unsent envelope. Never resend, relay or reassign it. A restriction after confirmed delivery cannot release a writer. |

Every `COMPLETED` event supplies a `Findings` array, empty when there are
no findings. For an issue assignment, also supply `Issue` with the
reserved binding. Each issue or finding update includes its `Id`,
`Phase`, exact `Start` record, `Finish` receipt with its canonical path
and revision, and `FinishPin` from the fingerprint of that receipt.
Persist the accepted completion in the ledger
before setting `Review.Completed[Id] = InputPin` in a subsequent review.
Intake checks that the completion matches the ledger, the current
assignment binding on that input pin and the canonical issue revisions.

On unknown delivery or a missing reply, keep the outstanding attempt.
Check the actual thread, root, dependencies and disposition on the next
authorized change. Reconcile pending and promised capacity once before
each turn. Keep claims even when the inputs or roster change. A confirmed
start does not supply independent coverage, a result or a test release.
Confirm uptake from the assigned thread's first matching action or dated
handoff on the assigned inputs. Apply this to issue and non-issue work.
Reuse verified records for unchanged inputs and reconcile only changed
assignments or missing evidence. Keep active claims and avoid duplicate
dispatch.
Settled checkpoints bind the original envelope for every attempt. The
coordinator restores that binding for older stored revisions from their
saved ledger. Direct callers with unbound checkpoints must reconcile from
the original records before replacing the checkpoint.
See the [synthetic caller](../../../tests/suites/workflow-scheduling/dispatch_fixtures.lua)
for the record shapes.
