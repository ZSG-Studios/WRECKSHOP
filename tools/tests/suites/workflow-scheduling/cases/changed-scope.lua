function run(t)
    local sample = t.sample()
    sample.Successor.Scope = t.other
    return t.reason("scope", sample, t.view, t.acknowledged)
end
