function run(t)
    local replacement = t.api.view(t.queue, 7, "replacement", {"A busy", "B free"}, {"writer held"})
    return t.api.compare(t.initial(), replacement).Rebalance
end
