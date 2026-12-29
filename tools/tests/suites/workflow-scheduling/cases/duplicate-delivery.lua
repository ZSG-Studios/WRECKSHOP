function run(t)
    local sample = t.sample()
    sample.Waiter.DeliveryState = "twice"
    if not t.reason("pickup-or-duplicate", sample, t.view, t.acknowledged) then return false end
    sample = t.sample()
    sample.Successor.Delivery = sample.Original.Delivery:upper()
    sample.Successor.Pickup = sample.Successor.Delivery
    return t.reason("pickup-or-duplicate", sample, t.view, t.acknowledged)
end
