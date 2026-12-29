function run(t)
    local event = t.sample()
    event.Original.Failure = t.failure .. "\n"
    event.Review.Failure = event.Original.Failure
    return t.reason("retain-failure", event, t.view, t.acknowledged)
end
