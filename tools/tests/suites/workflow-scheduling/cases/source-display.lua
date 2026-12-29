function run(t)
    local f = t.fixture("source_fixtures")
    local display = t.queue:gsub(f.marker, f.marker .. "\n### Current handoff\n" .. f.row, 1)
    return f.reconciles("missing", t.api.view(display, 7))
end
