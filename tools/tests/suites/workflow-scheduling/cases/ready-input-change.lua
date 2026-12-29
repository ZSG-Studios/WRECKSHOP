function run(t)
    local task = {Id = "A", EligibleOwners = {"one"}, WritePaths = {"src/a.rs"}, Requires = {}, InputPin = t.scope}
    local args = {View = t.view, Work = {task}}
    args.Previous = t.api.dispatch(args).Snapshot
    task.InputPin = t.other
    return t.api.dispatch(args).Plan ~= nil
end
