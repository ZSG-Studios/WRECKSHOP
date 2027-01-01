-- All identities, grants and observations are synthetic. No app actions.
function create(t)
    local f = t.fixture("turn_fixtures")
    local review = f.review
    review.BatchId = "S7/source-1"
    review.ReservedPaths = t.api.array()
    review.Released = {"S7-Z8/attempt-2/release"}
    review.Delivery = {
        By="MAIN", Root=t.api.root, Stage=7, BatchId=review.BatchId, AuthorityPin=t.scope,
        QueuePin=review.QueuePin, RosterPin=review.RosterPin, ActiveTurn=true, Reconciled=true,
        Delegation=true, CrossChat=true, Helpers=true, Ledger={}, Targets={
            one={Thread="thread-1", BeforeTurn="prior-1", Verified=true},
            two={Thread="thread-2", BeforeTurn="prior-2", Verified=true},
            three={Thread="thread-3", BeforeTurn="prior-3", Verified=true}
        }
    }
    f.bundle_file = ".data/team/Main/joint/dispatch-fixture-ac.md"
    f.single_file = ".data/team/Main/joint/dispatch-fixture-b.md"
    local records = {A = f.bundle_file, B = f.single_file, C = f.bundle_file .. "#helper-c"}
    for _, row in ipairs({f.a, f.b, f.c}) do
        row.Dispatch = {By="MAIN", Approved=true, Reserved=true, Objective="Update " .. row.Id,
                        Record=records[row.Id], Reviewer="reader", Stop="release source", InputPin=row.InputPin}
    end
    f.delivery = review.Delivery
    local base = path.join(t.api.root, "tools", "pipeline")
    local delivery = import("domains.scheduling.delivery", {rootdir = base, anonymous = true})
    function f.lookup(thread, key, ledger)
        return delivery.lookup(t.api, ledger or f.delivery.Ledger, thread, key)
    end
    function f.persist()
        local result = f.turn()
        assert(not result.Reconcile and result.Handoff, "Missing reviewed handoff")
        f.delivery.Ledger = t.api.clone(result.Handoff.Ledger)
        return result.Handoff
    end
    function f.event(slice, state)
        local work = slice.Work
        return {Envelope=slice.Envelope, Attempt=slice.Attempt, Id=work.Id, Owner=work.Owner,
                Thread=work.Thread, InputPin=work.InputPin,
                State=state, Verified=true, ProofPin=t.receipt}
    end
    function f.record(event)
        local updated = t.api.observe_delivery(f.delivery.Ledger, event)
        if not updated then return false end
        f.delivery.Ledger = updated
        return true
    end
    function f.sent(slice)
        local e = f.event(slice, "SENT")
        e.DeliveryId = "message-" .. slice.Work.Owner
        assert(f.record(e), "Missing synthetic sent receipt")
        local pickup = f.event(slice, "WORKING")
        pickup.DeliveryId, pickup.ProofPin = e.DeliveryId, t.other
        pickup.Kind, pickup.Turn, pickup.NewTurn = "action", "fresh-turn", true
        return pickup
    end
    return f
end
