function run(t)
    local sample = t.sample()
    sample.Waiter.Owner = "Other"
    return t.reason("assignment-or-owner", sample, t.view, t.acknowledged)
end
