function run(t)
    local f = t.fixture("source_fixtures")
    local rejected = 0
    for _, field in ipairs({"Stage", "Generation", "Producer"}) do
        local wrapped = t.api.clone(f.proof)
        wrapped[field] = {f.proof[field]}
        local result = t.api.source_release(f.source, 7, "P42", "S7-Z8", wrapped)
        if result.State ~= "reconcile" or result.Reason ~= "terminal-evidence"
            or result.ProductVerdict ~= "unknown" then return false end
        rejected = rejected + 1
    end
    return rejected == 3
end
