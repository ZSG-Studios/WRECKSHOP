function run(t, case_dir)
    local coordinator = import("coordinator", {
        rootdir=path.join(t.api.root, "tools", "pipeline", "domains", "scheduling"), anonymous=true})
    local a, b, c = "MAIN-delivery-1.json", "MAIN-delivery-2.json", "MAIN-delivery-3.json"
    if not coordinator.continuous(2, {b,a}) or coordinator.continuous(2, {a,c})
        or coordinator.continuous(1, {a,c}) then return false end
    local data = import("core.data", {rootdir=path.join(t.api.root, "tools", "pipeline"), anonymous=true})
    local first_file = path.join(case_dir, a)
    io.writefile(first_file .. ".interrupted.pending", "{")
    if not coordinator.continuous(0, os.files(path.join(case_dir, "MAIN-delivery-*.json"))) then return false end
    local snapshot = {Revision=1, Parent="initial"}
    local pin = coordinator.publish(t.api, data, first_file, snapshot)
    if pin ~= t.api.fingerprint(data.read(first_file))
        or not coordinator.continuous(1, os.files(path.join(case_dir, "MAIN-delivery-*.json"))) then return false end
    local f = t.fixture("dispatch_fixtures")
    local first = f.persist()
    local slice = first.Ready[1].Slices[1]
    f.sent(slice)
    local saved = {Ledger=f.delivery.Ledger, ObservedEvents={"prior"}, Rechecks={x="release"},
                   Checkpoint=f.turn().Checkpoint}
    if not saved.Checkpoint then return false end
    saved.Checkpoint.DeliveryHistory[slice.Attempt].Envelope = nil
    f.delivery.Ledger = nil
    f.review.Events = t.api.array({"current", "prior"})
    f.previous = coordinator.restore(t.api, f.review, saved)
    if table.concat(f.review.Events, ",") ~= "current,prior,release" then return false end
    if f.previous.DeliveryHistory[slice.Attempt].Envelope ~= slice.Envelope
        or saved.Checkpoint.DeliveryHistory[slice.Attempt].Envelope ~= nil then return false end
    local next_turn = f.turn()
    return not next_turn.Reconcile and #next_turn.Handoff.Ready == 0
        and next_turn.Handoff.Status[slice.Attempt] == "SENT"
end
