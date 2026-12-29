function run(t)
    return t.view.Valid and #t.api.sorted_keys(t.view.Products) == 3
        and t.view.Products["S7-A"].Owner == "Producer" and t.view.Products["S7-C"].Owner == "Waiting Owner"
end
