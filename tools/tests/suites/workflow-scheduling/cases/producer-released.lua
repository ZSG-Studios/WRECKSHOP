function run(t)
    local released = t.api.view(t.queue, 7, "original", {"A busy", "B free"}, {"writer released"})
    return t.api.compare(t.initial(), released).Rebalance
end
