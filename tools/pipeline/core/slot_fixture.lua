-- The active layout lease supplies the case ID and the copied project.
-- A focused refusal is only a diagnostic inside the no-lifetime control.
local data = import("data", {rootdir=os.scriptdir(), anonymous=true})

function allowed(root, host, id, command, subject, flags)
    assert(flags.offline == true, "Offline fixture arguments required")
    local focused = id == "receipt-refused-startup" and command == "test-case"
    for key in pairs(flags) do
        assert(key == "offline" or (key == "language" and command == "list") or
               (key == "test-inputs" and focused), "Unexpected fixture option")
    end
    if focused then
        local launch = import("launch", {rootdir=path.join(root,"tools/pipeline/backends",host), anonymous=true})
        assert(launch.startup().lifetime == false and subject == "launch-startup/leftover-process" and
               flags["test-inputs"] == path.join(root,"refusal-input.json"),
               "Expected the copied startup tree control")
        return true
    end
    local routes = {
        ["language-catalog"] = {list=true},
        ["nested-checkout"] = {list=true, ["test-case"]="native-guests/rust-shared-abi-v2"},
        ["check-missing-target"] = {addons=true, ["test-suite"]="native-guests"},
        ["unknown-addon-cli"] = {["check-addon"]="movement-nope"},
        ["removed-language"] = {list=true, ["check-addon"]={["movement-javascript"]=true,["movement-typescript"]=true}},
        ["receipt-refused-world"] = {world=true},
        ["receipt-refused-abi"] = {abi=true},
        ["receipt-refused-startup"] = {startup="blank"}
    }
    local expected = routes[id] and routes[id][command]
    assert((expected == true and not subject) or (type(expected) == "string" and subject == expected) or
           (type(expected) == "table" and expected[subject]), "Unexpected isolated fixture operation")
    return false
end

function control(inputs)
    local values = inputs["launch-startup"]
    assert(data.is_object(values) and values.Program == "unused-tree-control" and
           values.Dependencies == "unused-tree-control" and values.Work == ".data/refusal-packages",
           "Unexpected startup fixture inputs")
    for name in pairs(inputs) do assert(name == "launch-startup", "Unexpected fixture suite") end
    for key in pairs(values) do
        assert(key == "Program" or key == "Dependencies" or key == "Work", "Unexpected startup fixture field")
    end
end
