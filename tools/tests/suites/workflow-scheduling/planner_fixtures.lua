function create(t)
    local f = {
        bundles = {
            {Id = "A", EligibleOwners = {"one", "two"}},
            {Id = "B", EligibleOwners = {"one", "three"}},
            {Id = "C", EligibleOwners = {"one", "three"}},
            {Id = "D", EligibleOwners = {"busy"}}
        },
        split = {
            {Id = "A", EligibleOwners = {"one"}, HelperEligible = true},
            {Id = "B", EligibleOwners = {"one"}, HelperEligible = true},
            {Id = "C", EligibleOwners = {"one"}, HelperEligible = true},
            {Id = "Z", EligibleOwners = {"one"}}
        }
    }
    function f.count(map)
        local total = 0
        for _ in pairs(map) do total = total + 1 end
        return total
    end
    function f.request()
        return {View = t.view, Work = f.split, AvailableOwners = {"one"}}
    end
    function f.busy(with_capacity)
        local request = f.request()
        request.Previous = t.api.dispatch(request).Snapshot
        -- Z is claimed. Its parent may supervise but cannot take Y or lend seats to two.
        request.AvailableOwners = {}
        request.HelperOnlyParents = {"one"}
        request.Work = {
            f.split[1], f.split[2],
            {Id = "Y", EligibleOwners = {"one"}},
            {Id = "D", EligibleOwners = {"two"}, HelperEligible = true}
        }
        if with_capacity then
            request.Previous = t.api.dispatch(request).Snapshot
            request.HelperSlots = {one = 2}
            request.FreeHelpers = 2
        end
        return request
    end
    return f
end
