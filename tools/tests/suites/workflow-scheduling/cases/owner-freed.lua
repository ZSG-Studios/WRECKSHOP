function run(t)
    local freed = t.api.view(t.queue, 7, "original", {"A free", "B free"}, {"writer held"})
    return t.api.compare(t.initial(), freed).Rebalance
end
