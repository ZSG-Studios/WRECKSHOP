function run(t)
    local f = t.fixture("source_fixtures")
    local wrong = t.api.clone(f.proof)
    wrong.Producer = "S7-Z9"
    return f.reconciles("terminal-evidence", f.source, wrong, 7, "P42", "S7-Z9")
end
