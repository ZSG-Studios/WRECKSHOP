function run(t)
    local sample = t.sample()
    sample.Original.Invoked = nil
    return t.reason("retain-failure", sample, t.view, t.acknowledged)
end
