function run(t)
    local event = t.sample()
    local invalid = t.scope .. "\n"
    event.Original.Scope, event.Successor.Scope, event.Authority.Scope = invalid, invalid, invalid
    event.Waiter.Expected, event.Review.Scope = invalid, invalid
    return t.reason("scope", event, t.view, t.acknowledged)
end
