function run(t)
    local f = t.fixture("source_fixtures")
    local pending = t.api.clone(f.proof)
    pending.Released = false
    return f.reconciles("terminal-evidence", f.source, pending)
end
