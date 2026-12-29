function run(t)
    local sample = t.sample()
    sample.Control = "paused"
    return t.reason("stop", sample, t.view, t.acknowledged)
end
