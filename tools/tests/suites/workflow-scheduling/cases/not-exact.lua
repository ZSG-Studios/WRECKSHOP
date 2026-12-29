function run(t)
    local sample = t.sample()
    sample.Successor.Exact = false
    return t.reason("no-positive-release", sample, t.view, t.acknowledged)
end
