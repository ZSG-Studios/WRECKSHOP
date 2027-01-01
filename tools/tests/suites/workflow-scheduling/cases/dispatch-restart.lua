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
    if next_turn.Reconcile or #next_turn.Handoff.Ready ~= 0
        or next_turn.Handoff.Status[slice.Attempt] ~= "SENT" then return false end

    local pending = t.fixture("dispatch_fixtures")
    pending.split()
    table.insert(pending.review.Work, pending.b)
    pending.review.HelperSlots, pending.review.FreeHelpers = {}, 0
    local assigned_file = pending.bundle_file
    local anchor = "helper-c"
    assert(pending.c.Dispatch.Record == assigned_file .. "#" .. anchor,
        "Restart fixture C must point to the bundle file with one helper-c anchor")
    local offered = pending.persist().Ready
    local primary, unrelated
    for _, envelope in ipairs(offered) do
        if envelope.Thread == "thread-1" then primary = envelope
        elseif envelope.Thread == "thread-2" then unrelated = envelope end
    end
    if not primary or not unrelated or #offered ~= 2
        or not pending.record(pending.sent(primary.Slices[1])) then return false end
    pending.review.HelperOnlyParents = {"one"}
    pending.review.HelperSlots, pending.review.FreeHelpers = {one=1}, 1
    local turn = pending.turn()
    assert(not turn.Reconcile and turn.Handoff, "Restart helper turn failed to reconcile")
    local follow_up = turn.Handoff.Ready
    local helper = follow_up[1]
    assert(#follow_up == 1 and helper.Lookup and helper.Thread == "thread-1"
        and #helper.Slices == 1 and helper.Slices[1].Work.Id == "C",
        "Expected only helper C on thread-1 with a lookup key; held: "
        .. tostring(turn.Handoff.Held.C) .. "; deferred: " .. tostring(turn.Deferred.C))
    pending.delivery.Ledger = t.api.clone(turn.Handoff.Ledger)

    -- Simulate losing Ready on stdout after commit. Recover from saved bytes.
    local recovery_dir = path.join(case_dir, "recovery")
    os.mkdir(recovery_dir)
    local committed_file = path.join(recovery_dir, a)
    local committed_pin = coordinator.publish(t.api, data, committed_file, {
        Revision=1, Parent="initial", Stage=pending.review.Stage, Root=t.api.root,
        Ledger=pending.delivery.Ledger, ObservedEvents=t.api.array(), Rechecks={}
    })
    local persisted = data.read(committed_file)
    local recovery = coordinator.recovery(t.api, {
        Stage=persisted.Stage, Recover=true, Thread="thread-1", Lookup=helper.Lookup
    }, persisted.Ledger, 1, committed_pin)
    local record = pending.c.Dispatch.Record
    local expected = {
        Revision=1, Parent=committed_pin,
        Assignments={Envelope=helper.Envelope, Owner="one", Thread="thread-1", File=assigned_file, Slices=t.api.array({
            {Attempt=helper.Slices[1].Attempt, Id="C", Record=record, File=assigned_file, Anchor=anchor}
        })}
    }
    if t.api.fingerprint(recovery) ~= t.api.fingerprint(expected) then return false end

    local pcall = import("lib.lua.pcall", {anonymous=true})
    local function refuses(request, reason)
        local ok, problem = pcall(coordinator.recovery, t.api, request, persisted.Ledger, 1, committed_pin)
        return not ok and tostring(problem):find(reason, 1, true) ~= nil
    end
    if not refuses({Recover=true, Thread="thread-1"}, "No unique active assignment")
        or not refuses({Recover=true, Thread="thread-1", Lookup=unrelated.Envelope}, "No unique active assignment")
        or not refuses({Recover=true, Lookup=helper.Lookup}, "Recovery lookup requires a target thread") then
        return false
    end
    local legacy = coordinator.recovery(t.api, {Stage=persisted.Stage, Recover=true},
        persisted.Ledger, 1, committed_pin)
    return t.api.fingerprint(legacy) == t.api.fingerprint({Revision=1, Parent=committed_pin})
        and t.api.fingerprint(persisted) == committed_pin
        and t.api.fingerprint(data.read(committed_file)) == committed_pin
        and coordinator.continuous(1, os.files(path.join(recovery_dir, "MAIN-delivery-*.json")))
end
