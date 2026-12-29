function run(t)
    local f = t.fixture("source_fixtures")
    local held = f.with_row(f.row .. "\nMAIN P42 SOURCE HELD.")
    return f.reconciles("ambiguous-or-held", t.api.view(held, 7))
end
