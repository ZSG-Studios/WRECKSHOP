-- Check each menu inside its own task. The Linux task may come first.
function check(ctx, row, work_dir)
    local source = ctx.layout.source(ctx, "xmake.lua")
    local found, routed, active, compact_option = {}, {}, nil, 0
    local fixture = {}
    local menus = {
        ws = {default = '"list"', commands = ctx.inventory.Commands.Xmake, call = "entry.main_task(root)"},
        linux = {default = "nil", commands = ctx.inventory.Commands.XmakeLinux, call = "entry.main_task(root, true)"},
        ["ws-slot"] = {default = "nil", commands = ctx.inventory.Commands.XmakeSlot, call = "slot.main_task(root)"}
    }
    for line in source:gmatch("[^\n]+") do
        if line:match("^task%(") then active = line:match('^task%("([^"]+)"%)') end
        if line:find('"compact-role-publication-sha256"', 1, true) then
            assert(active == "ws" and line:find('{nil, "compact-role-publication-sha256", "kv", nil,', 1, true),
                   "Expected the explicit compact publication hash only on the primary ws task")
            compact_option = compact_option + 1
        end
        if active == "ws-slot-fixture" then
            local name, kind = line:match('{nil, "([a-z%-]+)", "([a-z]+)", nil,')
            if name then table.insert(fixture, name .. "=" .. kind) end
            if line:match("^%s*entry%.fixture_task%(root%)%s*$") then table.insert(fixture,"entry") end
        end
        local task = menus[active]
        if task then
            if line:match("^%s*(.-)%s*$") == task.call then
                if routed[active] then raise("Repeated Xmake route for %s", active) end
                routed[active] = true
            end
            for names in line:gmatch('{nil, "command", "v", ' .. task.default .. ', "([^"]+)"}') do
                if found[active] or names ~= table.concat(task.commands, ", ") then
                    raise("Xmake %s command inventory differs.", active)
                end
                found[active] = true
            end
        end
    end
    for name in pairs(menus) do
        if not found[name] then raise("Missing Xmake %s command menu", name) end
        if not routed[name] then raise("Missing Xmake %s entry point", name) end
    end
    assert(compact_option == 1, "Expected one primary compact publication hash option")
    assert(table.concat(fixture, ",") == "offline=k,language=kv,test-inputs=kv,command=v,subject=v,entry",
           "Missing or expanded slot fixture task")
    ctx.layout.contains(source, 'import("core.entry"', "xmake.lua")
    ctx.layout.contains(source, 'import("core.slot"', "xmake.lua")
    local slot = import("core.slot", {rootdir=path.join(ctx.root,"tools/pipeline"), anonymous=true})
    local normalized, step = slot.arguments({"check", "--language", "rust", "--offline", "--keep=2"})
    assert(step == "check" and table.concat(normalized, " ") == "--keep=2 --language=rust --offline check",
           "Selected-slot argument normalization changed")
    local offline = slot.arguments({"layout","--offline"})
    assert(table.concat(offline, " ") == "--offline layout", "Slot layout must retain the offline switch")
    -- Exercise only the argument and admission readers. No reservation,
    -- controller, Cargo invocation or launch belongs to this menu check.
    local binding = import("verification", {rootdir=path.join(ctx.root,"tools/pipeline/backends",ctx.host), anonymous=true})
    local function consumer(inputs)
        local request = {root=ctx.root, host=ctx.host, host_arch=ctx.host_arch, target=ctx.target,
                         target_arch=ctx.target_arch, can_execute=ctx.can_execute,
                         command="slot-consumer", inputs=inputs}
        slot.prepare(request)
        return request.slot_driver
    end
    local function denied(action, reason)
        local failure
        try {action, catch {function(err) failure = tostring(err) end}}
        assert(failure and (not reason or failure:find(reason,1,true)), failure or "Accepted invalid slot request")
    end
    local commands = import("core.commands", {rootdir=path.join(ctx.root,"tools/pipeline"), anonymous=true})
    local protect = import("lib.lua.setmetatable", {anonymous=true})
    local function refuse_compact(overrides, flags, subject, reason)
        local request = {root=ctx.root, command="build-compact-dev", host="windows", target="windows",
                         host_arch="x86_64", target_arch="x86_64", can_execute=true, inputs={}}
        for key, value in pairs(overrides) do request[key] = value end
        -- Stop before invoke can write argv or enter the build provider.
        protect(request, {__newindex=function() raise("Compact layout control reached provider dispatch") end})
        denied(function() commands.route(request, flags, subject, false) end, reason)
    end
    local windows_only = "Compact role publication requires primary Windows x64"
    for _, overrides in ipairs({
        {host="linux", target="linux"}, {host="macos", target="macos"},
        {host_arch="arm64", target_arch="arm64"}, {slot="fixture"}
    }) do
        refuse_compact(overrides, {offline=true}, nil, windows_only)
    end
    refuse_compact({}, {}, nil, "Missing --offline for build-compact-dev")
    refuse_compact({}, {offline=true, label="fixture"}, nil, "Unexpected --label for build-compact-dev")
    refuse_compact({}, {offline=true, ["target-os"]="windows"}, nil, "Compact build uses its fixed native target")
    refuse_compact({}, {offline=true}, "fixture", "Unexpected or missing subject for build-compact-dev")
    local function refuses(inputs, reason)
        denied(function() consumer(inputs) end, reason)
    end
    local subjects = {["check-addon"]="movement-rust",startup="blank"}
    local function check_route(argv)
        local inputs = {slot="fixture", job="inventory", argv=argv}
        local args, command, selected = slot.arguments(argv)
        assert(command == argv[1] and selected == argv[2] and table.concat(args," ") == table.concat(argv," "),
               "Selected slot identity changed")
        if ctx.can_execute and binding.slot_supported(ctx.host_arch,command) then
            assert(table.concat(slot.selection(ctx,argv)," ") == table.concat(args," "), "Changed selected slot arguments")
            if binding.slot_linker() then
                -- A supported command alone cannot provide reviewed host tools.
                denied(function() consumer(inputs) end,"Expected an absolute Linker")
            else
                local provider = consumer(inputs)
                assert(provider.isolated == true and provider.task == "ws-slot", "Lost isolated suite provider")
            end
        else
            denied(function() slot.selection(ctx,argv) end)
            refuses(inputs)
        end
    end
    for _, name in ipairs(ctx.inventory.Commands.XmakeSlot) do check_route({name,subjects[name]}) end
    check_route({"catalog","movement-rust"})
    local opts = {rootdir=path.join(ctx.root,"tools/pipeline/core"), anonymous=true}
    local fixtures = import("slot_fixture", opts)
    local host = import("slot_host", opts)
    assert(host.supported(work_dir,ctx.host_arch,"setup") == false, "Missing backend was admitted")
    local id, focus = "receipt-refused-startup", "launch-startup/leftover-process"
    local file = path.join(ctx.root,"refusal-input.json")
    local refusal = "Expected the copied startup tree control"
    -- Consult real descriptors only. This checks selectors, never host execution.
    for _, system in ipairs({"windows","linux","macos"}) do
        local backend = {rootdir=path.join(ctx.root,"tools/pipeline/backends",system), anonymous=true}
        local verify = import("verification",backend)
        local arch = import("platform",backend).describe().arch
        assert(verify.slot_supported("unknown","setup") == false, "Unknown architecture admitted")
        if verify.slot_linker() then
            local build = import("build",backend)
            assert(verify.slot_supported(arch) == true and build.slot_supported(arch) == true, "Missing lifecycle support")
            for _, name in ipairs(ctx.inventory.Commands.XmakeSlot) do
                assert(verify.slot_supported(arch,name) == build.slot_supported(arch,name), "Changed capability " .. name)
            end
            assert(verify.slot_supported(arch,"unknown") == false, "Lifecycle query admitted an unknown consumer")
        end
        local function focused(source, selector, owner)
            return fixtures.allowed(ctx.root,system,owner or id,"test-case",selector or focus,
                                    {offline=true,["test-inputs"]=source})
        end
        assert(fixtures.allowed(ctx.root,system,id,"startup","blank",{offline=true}) == false)
        if import("launch",backend).startup().lifetime == false then
            assert(focused(file), "Missing focused startup refusal")
        else
            denied(function() focused(file) end,refusal)
        end
        denied(function() focused(nil) end,refusal)
        denied(function() focused(path.join(work_dir,"other.json")) end,refusal)
        denied(function() focused(file,"launch-startup/blank") end,refusal)
        denied(function() focused(file,nil,"receipt-refused-abi") end,"Unexpected fixture option")
        denied(function() fixtures.allowed(ctx.root,system,id,"startup","blank",{offline=true,["test-inputs"]=file}) end,
               "Unexpected fixture option")
    end
    local tree = {Program="unused-tree-control", Dependencies="unused-tree-control", Work=".data/refusal-packages"}
    fixtures.control({["launch-startup"]=tree})
    denied(function() fixtures.control({["launch-startup"]=tree,other={}}) end, "Unexpected fixture suite")
    tree.Work = "somewhere-else"
    denied(function() fixtures.control({["launch-startup"]=tree}) end, "Unexpected startup fixture inputs")
    -- Windows x64 texts. Another host can refuse these earlier.
    refuses({slot="fixture", job="inventory", argv={"catalog","movement-unknown"}}, "Unknown isolated catalog subject")
    refuses({slot="fixture", job="inventory", argv={"startup","blank"}, Program="foreign"},
            "Unexpected validation lifecycle input Program")
    refuses({slot="fixture", job="inventory", argv={"catalog"}, last="false"}, "Expected boolean last")
    refuses({slot="fixture", argv={"catalog"}}, "Expected an explicit validation job")
    local driver = ctx.layout.source(ctx, "tools/pipeline/domains/build/lifecycle-native/src/driver.rs")
    ctx.layout.contains(driver, 'args(["ws-slot","-P"])', "slot driver")
    ctx.layout.contains(driver, 'request["argv"].as_array()', "slot arguments")
    local duplicate, ambiguous = "Unknown or duplicate validation argument", "Ambiguous validation option value"
    local count = "Expected one validation command and optional subject"
    local step = "Unsupported selected validation step"
    for index, row in ipairs({
        {{"--steam","build"}, duplicate},
        {{"build","extra"}, "Unexpected or missing subject for build"},
        {{"init-slot"}, step},
        {{"run"}, step},
        {{"--offline","--offline","test"}, duplicate},
        {{"--language","--offline","check"}, "Invalid validation option"},
        {{"--target-os=linux","setup"}, duplicate},
        {{"startup","movement"}, "Only blank has the startup suite"},
        {{"startup"}, "Unexpected or missing subject for startup"},
        {{"catalog","blank","extra"}, count},
        {{"catalog","--language=rust"}, "Unexpected --language for catalog"},
        {{"layout","--label=no"}, ambiguous},
        {{"startup","blank","--label=a--b"}, "Invalid validation run label"},
        {{"check","--language=YES"}, ambiguous},
        {{"--offline=false","build"}, ambiguous},
        {{"check-addon","one","two"}, count}}) do
        local problem
        try {function() slot.arguments(row[1]) end, catch {function(errors) problem = tostring(errors) end}}
        assert(problem and problem:find(row[2], 1, true),
               "Wrong selected-slot argument refusal " .. index .. ": " .. tostring(problem))
    end
    ctx.layout.contains(ctx.layout.source(ctx, "tools/pipeline/core/entry.lua"),
                        "commands.route(ctx, flags, subject, legacy_linux)", "tools/pipeline/core/entry.lua")
    return true
end
