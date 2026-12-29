function run(t)
    local f = t.fixture("source_fixtures")
    local result = t.api.source_release(f.source, 7, "P42", "S7-Z8", nil)
    if result.State ~= "reconcile" or result.Reason ~= "terminal-evidence" then return false end
    for _, value in ipairs({"rc=1 rc=0", "rc=", "rc=unknown", "rc=1.5"}) do
        local declaration = t.replace(f.row, "rc=1", value)
        local proof = t.api.clone(f.proof)
        proof.RowPin = t.api.pin(declaration)
        local view = t.api.view(f.with_row(declaration), 7)
        if not f.reconciles("terminal-evidence", view, proof) then return false end
    end
    return true
end
