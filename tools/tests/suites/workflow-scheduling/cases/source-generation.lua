function run(t)
    local f = t.fixture("source_fixtures")
    return f.reconciles("missing", f.source, f.proof, 7, "P4")
end
