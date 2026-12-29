function run(t)
    local coordinator = import("coordinator", {
        rootdir=path.join(t.api.root, "tools", "pipeline", "domains", "scheduling"), anonymous=true})
    local a, b, c = "MAIN-delivery-1.json", "MAIN-delivery-2.json", "MAIN-delivery-3.json"
    if not coordinator.continuous(2, {b,a}) or coordinator.continuous(2, {a,c})
        or coordinator.continuous(1, {a,c}) then return false end
    local f = t.fixture("dispatch_fixtures")
    local first = f.persist()
    local slice = first.Ready[1].Slices[1]
    f.sent(slice)
    local saved = {Ledger=f.delivery.Ledger, ObservedEvents={"prior"}, Rechecks={x="release"}}
    f.delivery.Ledger = nil
    f.review.Events = t.api.array({"current", "prior"})
    coordinator.restore(t.api, f.review, saved)
    if table.concat(f.review.Events, ",") ~= "current,prior,release" then return false end
    local next_turn = f.turn()
    return not next_turn.Reconcile and #next_turn.Handoff.Ready == 0
        and next_turn.Handoff.Status[slice.Attempt] == "SENT"
end
