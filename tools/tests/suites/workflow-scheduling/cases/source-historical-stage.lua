function run(t)
    local f = t.fixture("source_fixtures")
    return f.reconciles("section", t.api.view(t.newStage .. "\n" .. f.moved, 7))
end
