function run(t)
    local sample = t.sample()
    sample.Control = "denied"
    return t.reason("stop", sample, t.view, t.acknowledged)
end
