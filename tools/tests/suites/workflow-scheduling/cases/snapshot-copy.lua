function run(t)
    local mutable = t.api.view(t.queue, 7)
    local old = t.api.dispatch({View = mutable}).Snapshot
    mutable.Products["S7-A"].Pin = t.other
    return old.Products["S7-A"].Pin == t.view.Products["S7-A"].Pin
        and t.api.dispatch({View = mutable, Previous = old}).Plan ~= nil
end
