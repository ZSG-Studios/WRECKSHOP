-- The pre-start budget affects only ownership observation. Collection remains held.
function wait_for_ownership(context, trial, adapter)
    local tick = adapter.host_tick(context)
    local seconds = 30
    if tick ~= nil and tick < trial.AnchorTick then
        seconds = seconds + math.ceil((trial.AnchorTick - tick) / 60)
    end
    return adapter.wait_signal(context, adapter.BeforeB, adapter.Signals[adapter.BeforeB], seconds)
end

function require_companions(providers)
    for _, name in ipairs({"Get-LiveManagedTrialNativeObservation", "Get-LiveManagedTrialHostReceipt",
                           "Resolve-LiveTrialPublicFinish"}) do
        assert(type(providers[name]) == "function", "Selected trial awaits its reviewed public observer: " .. name)
    end
end

function collect()
    raise("Supplemental gameplay collection is held pending an approved producer and observation route")
end
