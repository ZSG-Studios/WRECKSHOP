function run(t)
    local f = t.fixture("source_fixtures")
    return f.reconciles("section", f.source, f.proof, 6, "P42", "S6-Z8")
end
