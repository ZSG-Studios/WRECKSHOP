function run(t)
    local combined = t.api.view(t.queue, 7, "original", {"A busy\nB free"}, {"writer held"})
    return t.api.compare(t.initial(), combined).Rebalance
end
