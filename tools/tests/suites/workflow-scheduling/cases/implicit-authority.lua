function run(t)
    local sample = t.sample()
    sample.Authority.Explicit = false
    return t.reason("authority", sample, t.view, t.acknowledged)
end
