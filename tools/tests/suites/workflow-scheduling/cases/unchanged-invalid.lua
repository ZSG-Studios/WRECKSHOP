function run(t)
    local duplicate = t.api.view(t.duplicate(), 7)
    local unready_text = t.replace(t.queue, "S7-B · Producer READY.", "S7-B · Producer HELD.")
    local unready = t.api.view(unready_text, 7)
    local missing = t.api.view(t.replace(t.queue,
        "2001-01-02 00:00 UTC · S7-B · Producer READY. Authorized continuation.", ""), 7)
    local stable = {
        t.api.compare(duplicate, t.api.view(t.duplicate(), 7)),
        t.api.compare(unready, t.api.view(unready_text, 7))
    }
    local transitions = {
        t.api.compare(missing, unready), t.api.compare(unready, missing),
        t.api.compare(t.view, duplicate), t.api.compare(duplicate, t.view)
    }
    for _, delta in ipairs(stable) do
        if delta.Reconcile or delta.Rebalance or #delta.Tasks ~= 0 then return false end
    end
    for _, delta in ipairs(transitions) do
        if delta.Reconcile or not delta.Rebalance or #delta.Tasks ~= 1 or delta.Tasks[1] ~= "S7-B" then return false end
    end
    return #stable == 2 and #transitions == 4 and duplicate.Products["S7-B"] == false
        and unready.Products["S7-B"] == false and missing.Products["S7-B"] == nil
end
