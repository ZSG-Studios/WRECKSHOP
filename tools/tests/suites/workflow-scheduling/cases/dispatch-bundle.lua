function run(t)
    local f = t.fixture("dispatch_fixtures")
    f.split()
    local handoff = f.turn().Handoff
    if #handoff.Ready ~= 1 then return false end
    local envelope = handoff.Ready[1]
    local a, c = envelope.Slices[1], envelope.Slices[2]
    return envelope.Owner == "one" and envelope.Thread == "thread-1" and #envelope.Slices == 2
        and a.Work.Id == "A" and a.Work.Helper == false and c.Work.Id == "C" and c.Work.Helper == true
        and a.Work.Assignment == "AC" and c.Work.Parent == "one" and a.Attempt ~= c.Attempt
        and a.IntegrationOwner == "one" and c.IntegrationOwner == "one"
        and a.Work.InputPin == t.scope and c.Work.WritePaths[1] == "src/c.rs"
        and envelope.Message:find("Update A", 1, true) and envelope.Message:find(c.Attempt, 1, true)
        and envelope.Message:find("Integration owner: one.", 1, true)
        and not envelope.Message:find("Integration owner: MAIN.", 1, true)
        and handoff.Status[a.Attempt] == "READY" and handoff.Status[c.Attempt] == "READY"
        and #t.api.sorted_keys(f.delivery.Ledger) == 0 and #f.review.Claims == 0
end
