function run(t)
    return t.reason("incomplete-view", t.sample(), t.api.view(t.queue, 9), t.acknowledged)
end
