function run(t)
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
    routes.review.Work = {routes.b}
    routes.b.Id, routes.b.Parallel.Assignment = "WS-278", "WS-278"
    routes.b.Dispatch.Record = "markdowns/issues/WS-278/README.md"
    local issue_ready = routes.turn().Handoff.Ready
    if #issue_ready ~= 1 or issue_ready[1].Message ~= "Read"
        or issue_ready[1].Slices[1].Work.Id ~= "WS-278"
        or issue_ready[1].Slices[1].Work.Record ~= routes.b.Dispatch.Record then return false end

    routes.b.Dispatch.Record = "markdowns/issues/WS-278/README.md#verification"
    local issue_handoff = routes.persist()
    local issue = routes.lookup("thread-2")
    if not issue or issue.Envelope ~= issue_handoff.Ready[1].Envelope or #issue.Slices ~= 1
        or issue.Slices[1].Id ~= "WS-278" or issue.Slices[1].Record ~= routes.b.Dispatch.Record
        or issue.File ~= "markdowns/issues/WS-278/README.md"
        or issue.Slices[1].Anchor ~= "verification" then return false end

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
