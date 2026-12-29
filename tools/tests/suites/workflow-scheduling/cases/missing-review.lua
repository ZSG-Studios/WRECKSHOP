function run(t)
    local sample = t.sample()
    sample.Review = nil
    return t.reason("missing-evidence", sample, t.view, t.acknowledged)
end
