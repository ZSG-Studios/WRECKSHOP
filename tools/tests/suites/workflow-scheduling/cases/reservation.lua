function run(t)
    if not t.reason("authority", t.sample(), t.changed(), t.acknowledged) then return false end
    local event, view = t.sample(), t.api.clone(t.view)
    view.Workflow, event.Authority.Workflow = nil, nil
    if not t.reason("incomplete-view", event, view, t.ledger) then return false end
    view.Workflow, event.Authority.Workflow = t.view.Workflow, t.view.Workflow
    view.Routing = nil
    if not t.reason("incomplete-view", event, view, t.ledger) then return false end
    view.Routing = t.view.Routing
    view.Products["S7-A"].Pin, event.Original.Assignment, event.Authority.OriginalAssignment = "", "", ""
    return t.reason("incomplete-view", event, view, t.ledger)
end
