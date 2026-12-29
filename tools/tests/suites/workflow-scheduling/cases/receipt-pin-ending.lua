function run(t)
    local event = t.sample()
    event.Successor.Receipt = t.receipt .. "\n"
    event.Review.Receipt = event.Successor.Receipt
    return t.reason("no-positive-release", event, t.view, t.acknowledged)
end
