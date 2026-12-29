function run(t)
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
