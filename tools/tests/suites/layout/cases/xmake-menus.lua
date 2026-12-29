-- Check each menu inside its own task. The Linux task may come first.
function check(ctx, row, work_dir)
    local source = ctx.layout.source(ctx, "xmake.lua")
    local found, routed, active = {}, {}, nil
    local fixture = {}
    local menus = {
        ws = {default = '"list"', commands = ctx.inventory.Commands.Xmake, call = "entry.main_task(root)"},
        linux = {default = "nil", commands = ctx.inventory.Commands.XmakeLinux, call = "entry.main_task(root, true)"},
        ["ws-slot"] = {default = "nil", commands = ctx.inventory.Commands.XmakeSlot, call = "slot.main_task(root)"}
    }
    for line in source:gmatch("[^\n]+") do
        if line:match("^task%(") then active = line:match('^task%("([^"]+)"%)') end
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
    local function refuses(inputs)
        denied(function() consumer(inputs) end)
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
    denied(function() fixtures.control({["launch-startup"]=tree,other={}}) end)
    tree.Work = "somewhere-else"
    denied(function() fixtures.control({["launch-startup"]=tree}) end)
    refuses({slot="fixture", job="inventory", argv={"catalog","movement-unknown"}})
    refuses({slot="fixture", job="inventory", argv={"startup","blank"}, Program="foreign"})
    refuses({slot="fixture", job="inventory", argv={"catalog"}, last="false"})
    refuses({slot="fixture", argv={"catalog"}})
    local driver = ctx.layout.source(ctx, "tools/pipeline/domains/build/lifecycle-native/src/driver.rs")
    ctx.layout.contains(driver, 'args(["ws-slot","-P"])', "slot driver")
    ctx.layout.contains(driver, 'request["argv"].as_array()', "slot arguments")
    for _, invalid in ipairs({{"--steam","build"}, {"build","extra"}, {"init-slot"}, {"run"},
        {"--offline","--offline","test"}, {"--language","--offline","check"}, {"--target-os=linux","setup"},
        {"startup","movement"}, {"startup"}, {"catalog","blank","extra"}, {"catalog","--language=rust"},
        {"layout","--label=no"}, {"startup","blank","--label=a--b"}, {"check","--language=YES"},
        {"--offline=false","build"}, {"check-addon","one","two"}}) do
        local denied = false
        try {function() slot.arguments(invalid) end, catch {function() denied = true end}}
        assert(denied, "Accepted invalid selected-slot arguments")
    end
    ctx.layout.contains(ctx.layout.source(ctx, "tools/pipeline/core/entry.lua"),
                        "commands.route(ctx, flags, subject, legacy_linux)", "tools/pipeline/core/entry.lua")
    local adapter = "tools/xmake.ps1"
    if os.isfile(path.join(ctx.root, adapter)) then
        ctx.layout.pattern(ctx.layout.source(ctx, adapter), "&%s+%$xmake%s+ws%s+%-P%s+%$root%f[^%w_]", adapter)
    end
    return true
end
