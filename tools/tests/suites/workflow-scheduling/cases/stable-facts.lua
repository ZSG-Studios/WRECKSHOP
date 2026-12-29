function run(t)
    local reordered = t.api.view(t.queue, 7, "original", {"B free", "A busy"}, {"writer held"})
    return t.api.compare(t.initial(), reordered).Rebalance == false
end
