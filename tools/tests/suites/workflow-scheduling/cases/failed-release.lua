function run(t)
    local sample = t.sample()
    sample.Successor.State = "failed-released"
    return t.reason("no-positive-release", sample, t.view, t.acknowledged)
end
