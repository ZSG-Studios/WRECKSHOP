function run(t)
    local f = t.fixture("source_fixtures")
    local history = t.queue .. "\n### Stage 7 workflow reservations\n" .. f.row
    return f.reconciles("missing", t.api.view(history, 7))
end
