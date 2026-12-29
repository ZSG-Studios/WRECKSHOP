function run(t)
    local f = t.fixture("source_fixtures")
    local duplicate = f.with_row(f.row .. "\n" .. f.row)
    return f.reconciles("ambiguous-or-held", t.api.view(duplicate, 7))
end
