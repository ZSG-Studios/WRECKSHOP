local function issue_fixture(t, case_dir, id)
    local folder = path.join(case_dir, "markdowns", "issues", id)
    os.mkdir(folder)
    local bodies = {"# " .. id .. " — Fixture\n", "# Repair\n", "# Review\n", "# Verification\n"}
    for i, name in ipairs({"README.md", "repair.md", "review.md", "verification.md"}) do
        io.writefile(path.join(folder, name), bodies[i], {encoding="binary"})
    end
    return bodies
end

local function issue_revision(t, bodies)
    local pins = {}
    for _, body in ipairs(bodies) do table.insert(pins, t.api.pin(body) .. "\n") end
    return t.api.pin(table.concat(pins))
end

local function issue_binding(t, id, phase, body, bodies)
    return {Id=id, Phase=phase, Start={
        path="markdowns/issues/" .. id .. "/" .. phase .. ".md",
        baseline="v1:" .. id .. ":" .. phase .. ":" .. tostring(#body) .. ":" .. issue_revision(t, bodies)}}
end

local function legacy_release(t, routes, row, slice, issue)
    local original = routes.delivery.Ledger
    local ledger = t.api.clone(original)
    local item = ledger[slice.Attempt]
    item.Work.CompletionCheck, item.Work.Issue = nil, nil
    local attempt = t.api.fingerprint(item.Work)
    ledger[slice.Attempt], ledger[attempt] = nil, item
    -- Re-pin the envelope and every observation to replay authentic legacy work.
    item.Envelope = t.api.fingerprint(t.api.sorted_keys(ledger))
    for _, event in ipairs(item.Events) do
        event.Attempt, event.Envelope = attempt, item.Envelope
    end
    local ledger_pin = t.api.fingerprint(ledger)
    local expected_hold = issue and "legacy-issue-completion" or "already-released"
    local function replays_release(result)
        return not result.Reconcile and result.Handoff.Status[attempt] == "RELEASED"
            and result.Handoff.Held[row.Id] == expected_hold and #result.Handoff.Ready == 0
            and t.api.fingerprint(result.Handoff.Ledger) == ledger_pin
    end
    routes.delivery.Ledger = ledger
    local released = routes.turn()
    routes.review.Completed[row.Id] = row.InputPin
    local claimed = routes.turn()
    routes.review.Completed[row.Id] = nil
    local unrouted_refused
    if issue then
        local dispatch = row.Dispatch
        row.Dispatch = nil
        -- The saved issue record still governs the alias after routing is removed.
        local unrouted = routes.turn()
        routes.review.Completed[row.Id] = row.InputPin
        unrouted_refused = routes.held()
        routes.review.Completed[row.Id] = nil
        row.Dispatch = dispatch
        unrouted_refused = replays_release(unrouted) and unrouted_refused
    end
    routes.delivery.Ledger = original
    if not replays_release(released) then return false end
    if issue then return claimed.Reconcile == true and unrouted_refused end
    return not claimed.Reconcile and claimed.Deferred[row.Id] == "completed"
        and claimed.Handoff.Status[attempt] == "RELEASED" and #claimed.Handoff.Ready == 0
end

local function completed(routes, row, slice)
    local result = routes.turn()
    return not result.Reconcile and result.Deferred[row.Id] == "completed"
        and result.Handoff.Status[slice.Attempt] == "COMPLETED" and #result.Handoff.Ready == 0
end

local function refuse_retarget(routes, row, slice, record, binding)
    local original_record, original_binding = row.Dispatch.Record, row.Dispatch.Issue
    row.Dispatch.Record, row.Dispatch.Issue = record, binding
    local refused = routes.turn().Reconcile == true
    row.Dispatch.Record, row.Dispatch.Issue = original_record, original_binding
    return refused and completed(routes, row, slice)
end

local function issue_completion(t, routes, case_dir)
    local id, phase = "WS-278", "verification"
    local alias = "issue-alias"
    local folder = path.join(case_dir, "markdowns", "issues", id)
    local verification = path.join(folder, phase .. ".md")
    local bodies = issue_fixture(t, case_dir, id)

    routes.review.Work = {routes.b}
    routes.b.Id, routes.b.Parallel.Assignment = id, id
    routes.b.Dispatch.Record = "markdowns/issues/" .. id .. "/README.md#verification"
    if routes.turn().Deferred[id] ~= "dispatch-issue-baseline" then return false end
    routes.review.Completed[id] = routes.b.InputPin
    if not routes.turn().Reconcile then return false end
    routes.review.Delivery = nil
    if not routes.turn().Reconcile then return false end
    routes.b.Id = alias
    routes.review.Completed = {[alias]=t.scope}
    if not routes.turn().Reconcile then return false end
    routes.review.Delivery = routes.delivery
    if not routes.turn().Reconcile then return false end
    routes.b.Parallel.Assignment = alias
    routes.review.Completed = {}
    local binding = issue_binding(t, id, phase, bodies[4], bodies)
    local start = binding.Start
    routes.b.Dispatch.Issue = binding
    local handoff = routes.persist()
    local first = handoff.Ready[1]
    local issue = routes.lookup("thread-2")
    if #handoff.Ready ~= 1 or first.Message ~= "Read" or not issue or issue.Envelope ~= first.Envelope
        or #issue.Slices ~= 1 or issue.Slices[1].Id ~= alias or issue.Slices[1].Record ~= routes.b.Dispatch.Record
        or issue.File ~= "markdowns/issues/" .. id .. "/README.md"
        or issue.Slices[1].Anchor ~= "verification" then return false end

    local slice = first.Slices[1]
    local pickup = routes.sent(slice)
    if not routes.record(pickup) then return false end
    local release = routes.event(slice, "RELEASED")
    release.Released, release.DeliveryId, release.ProofPin = true, pickup.DeliveryId, t.scope
    if not routes.record(release) then return false end
    if not legacy_release(t, routes, routes.b, slice, true) then return false end
    routes.review.Completed[alias] = routes.b.InputPin
    if not routes.turn().Reconcile then return false end

    local finish = routes.event(slice, "COMPLETED")
    finish.DeliveryId, finish.ProofPin = pickup.DeliveryId, t.waiterPin
    finish.Findings = t.api.array()
    if routes.record(finish) then return false end
    local update = {Id=id, Phase=phase, Start=start, Finish={path=start.path, revision=issue_revision(t, bodies)}}
    finish.Issue = update
    update.FinishPin = t.api.fingerprint(update.Finish)
    if routes.record(finish) then return false end
    local original = bodies[4]
    for _, rejected in ipairs({"\n- pending\n", "\nText.\n**State** Review\n", "\nText.\n" .. string.char(0)}) do
        bodies[4] = original .. rejected
        io.writefile(verification, bodies[4], {encoding="binary"})
        update.Finish.revision = issue_revision(t, bodies)
        update.FinishPin = t.api.fingerprint(update.Finish)
        if routes.record(finish) then return false end
    end
    update.Finish.revision = t.scope
    update.FinishPin = t.api.fingerprint(update.Finish)
    bodies[4] = original .. "\nThe fixture observed the expected completion control.\n"
    io.writefile(verification, bodies[4], {encoding="binary"})
    if routes.record(finish) then return false end
    update.Finish.revision = issue_revision(t, bodies)
    if routes.record(finish) then return false end
    update.FinishPin = t.api.fingerprint(update.Finish)
    update.Phase = "review"
    if routes.record(finish) then return false end
    update.Phase = phase
    finish.Findings = {update}
    if routes.record(finish) then return false end
    finish.Findings = t.api.array()
    if not routes.record(finish) or routes.record(finish) then return false end
    if not completed(routes, routes.b, slice) then return false end

    local other_id = "WS-280"
    local other_bodies = issue_fixture(t, case_dir, other_id)
    local other_issue = issue_binding(t, other_id, phase, other_bodies[4], other_bodies)
    local other_phase = issue_binding(t, id, "review", bodies[3], bodies)
    local other_start = issue_binding(t, id, phase, bodies[4], bodies)
    local original_record = routes.b.Dispatch.Record
    if not refuse_retarget(routes, routes.b, slice, "markdowns/issues/" .. other_id .. "/README.md#verification", other_issue)
        or not refuse_retarget(routes, routes.b, slice, original_record, other_phase)
        or not refuse_retarget(routes, routes.b, slice, start.path, binding)
        or not refuse_retarget(routes, routes.b, slice, original_record, other_start) then return false end
    io.writefile(verification, bodies[4] .. "\nA later finding changes the issue revision.\n", {encoding="binary"})
    if not routes.turn().Reconcile then return false end
    io.writefile(verification, bodies[4], {encoding="binary"})
    return true
end

local function empty_nonissue_completion(t, routes, case_dir)
    local handoff = routes.persist()
    local slice = handoff.Ready[1].Slices[1]
    if slice.Work.Id ~= routes.a.Id or slice.Work.Issue ~= nil then return false end
    local pickup = routes.sent(slice)
    if not routes.record(pickup) then return false end
    local release = routes.event(slice, "RELEASED")
    release.Released, release.DeliveryId, release.ProofPin = true, pickup.DeliveryId, t.scope
    if not routes.record(release) or not legacy_release(t, routes, routes.a, slice, false) then return false end

    local finish = routes.event(slice, "COMPLETED")
    finish.DeliveryId, finish.ProofPin, finish.Findings = pickup.DeliveryId, t.waiterPin, t.api.array()
    if not routes.record(finish) then return false end
    routes.review.Completed[routes.a.Id] = routes.a.InputPin
    if not completed(routes, routes.a, slice) then return false end

    local id = "WS-277"
    local bodies = issue_fixture(t, case_dir, id)
    local issue = issue_binding(t, id, "repair", bodies[2], bodies)
    return refuse_retarget(routes, routes.a, slice, issue.Start.path, issue)
end

local function finding_completion(t, routes, case_dir)
    local id = "WS-279"
    local pages = issue_fixture(t, case_dir, id)
    local update = issue_binding(t, id, "repair", pages[2], pages)
    local handoff = routes.persist()
    local slice = handoff.Ready[1].Slices[1]
    if slice.Work.Id ~= "A" or slice.Work.Issue ~= nil then return false end
    local pickup = routes.sent(slice)
    if not routes.record(pickup) then return false end
    local release = routes.event(slice, "RELEASED")
    release.Released, release.DeliveryId, release.ProofPin = true, pickup.DeliveryId, t.scope
    if not routes.record(release) then return false end

    local complete = routes.event(slice, "COMPLETED")
    complete.DeliveryId, complete.ProofPin = pickup.DeliveryId, t.waiterPin
    update.Finish = {path=update.Start.path, revision=issue_revision(t, pages)}
    complete.Findings = {update}
    update.FinishPin = t.api.fingerprint(update.Finish)
    if routes.record(complete) then return false end
    pages[2] = pages[2] .. "\nObserved the specific wrong completion receipt during a non-issue inspection.\n"
    io.writefile(path.join(case_dir, update.Start.path), pages[2], {encoding="binary"})
    update.Finish.revision = issue_revision(t, pages)
    update.FinishPin = t.api.fingerprint(update.Finish)
    if not routes.record(complete) then return false end
    routes.review.Completed.A = routes.a.InputPin
    return completed(routes, routes.a, slice)
end

function run(t, case_dir)
    local review = t.fixture("dispatch_fixtures")
    review.a.WritePaths = t.api.array()
    local ready = review.turn().Handoff.Ready
    local first_review, writable = ready[1], ready[2]
    if #ready ~= 2 or first_review.Owner ~= "one" or #first_review.Slices ~= 1
        or first_review.Message ~= "Check" or first_review.File ~= review.bundle_file or writable.Owner ~= "two"
        or #writable.Slices ~= 1 or writable.Message ~= "Read" or writable.File ~= review.single_file then return false end
    local reviewed, written = first_review.Slices[1], writable.Slices[1]
    if reviewed.Work.Id ~= "A" or reviewed.Work.Owner ~= "one" or reviewed.Work.Parent ~= "one"
        or reviewed.Work.InputPin ~= t.scope or #reviewed.Work.WritePaths ~= 0
        or #reviewed.Work.Requires ~= 0 or reviewed.IntegrationOwner ~= false
        or written.Work.Id ~= "B" or written.Work.InputPin ~= t.waiterPin
        or written.Work.WritePaths[1] ~= "src/b.rs" or written.Work.Requires[1] ~= review.b.Requires[1]
        or written.IntegrationOwner ~= "two" then return false end
    if reviewed.Work.Record ~= review.a.Dispatch.Record or written.Work.Record ~= review.b.Dispatch.Record then
        return false
    end

    local routes = t.fixture("dispatch_fixtures")
    local findings = t.fixture("dispatch_fixtures")
    findings.review.Work = {findings.a}
    local empty = t.fixture("dispatch_fixtures")
    empty.review.Work = {empty.a}
    local accepted, root = false, t.api.root
    try {
        function ()
            t.api.root = case_dir
            routes.delivery.Root = case_dir
            findings.delivery.Root = case_dir
            empty.delivery.Root = case_dir
            accepted = issue_completion(t, routes, case_dir) and finding_completion(t, findings, case_dir)
                and empty_nonissue_completion(t, empty, case_dir)
        end,
        finally {function () t.api.root = root end}
    }
    if not accepted then return false end

    local invalid = t.fixture("dispatch_fixtures")
    for _, record in ipairs({"existing handoff", "../dispatch.md", "/dispatch.md", "dispatch.exe", "dispatch.md#two words"}) do
        invalid.a.Dispatch.Record = record
        local result = invalid.turn()
        if result.Deferred.A ~= "dispatch-scope" or #result.Handoff.Ready ~= 1
            or result.Handoff.Ready[1].Slices[1].Work.Id ~= "B" then return false end
    end

    local f = t.fixture("dispatch_fixtures")
    f.a.Dispatch.Reviewer = "one "
    if f.turn().Deferred.A ~= "dispatch-scope" then return false end
    f.a.Dispatch.Reviewer = "ONE"
    if f.turn().Deferred.A ~= "dispatch-owner" then return false end
    f.a.Dispatch.Reviewer = "reader"
    f.delivery.Targets.one.Thread = "thread-2"
    local first = f.persist()
    if first.Held.A ~= "dispatch-owner" or #first.Ready ~= 1 or first.Ready[1].Thread ~= "thread-2" then
        return false
    end
    f.roster = f.roster:gsub("thread%-2", "replaced")
    f.review.RosterPin = t.api.pin(f.roster)
    if not f.held() then return false end
    f.delivery.RosterPin = f.review.RosterPin
    f.delivery.Targets.two.Thread = "replaced"
    local now = f.turn()
    return now.Deferred.B == "claimed" and now.Handoff.Held.B == "owner-changed"
        and #now.Handoff.Ready == 0
end
