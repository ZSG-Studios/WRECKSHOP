function run(t)
    local sample = t.sample()
    sample.Authority.To = "S7-D"
    return t.reason("authority", sample, t.view, t.acknowledged)
end
