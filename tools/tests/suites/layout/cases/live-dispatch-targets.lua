-- Compare the public fixture routes with the exact ordered suites they select.
-- The live routes share a native command provider. Never enter it during layout.
local targets = {
    ["test-live-graph"] = {"launch-graph"},
    ["test-live-compare"] = {"gameplay-compare"},
    ["test-live-observations"] = {"gameplay-observations", "rendering-display", "gameplay-full-plan", "gameplay-d29"},
    ["test-live-performance"] = {"rendering-performance", "rendering-physics"},
    ["test-live-impairment"] = {"gameplay-impairment"},
    ["test-live-simulator"] = {"gameplay-simulator"},
    ["test-live-contact-denial"] = {"gameplay-contact-denial", "gameplay-contact-encounter",
                                    "gameplay-contact-presenter", "gameplay-contact-lifecycle"},
    ["test-live-pins"] = {"launch-pins"},
    ["test-live-trial-routing"] = {"launch-trial-routing"},
    ["test-live-rejoin"] = {"gameplay-rejoin"},
    ["test-live-replacement"] = {"gameplay-replacement"},
    ["test-live-variants"] = {"gameplay-variants"},
    ["test-live-trace"] = {"gameplay-trace", "gameplay-movement"},
    ["test-live-fixtures"] = {"launch-fixtures"}
}

local live = {
    ["launch.session"] = {"live-session", "live-pin-capture"},
    ["launch.stage"] = {"live-stage"},
    ["launch.public"] = {"live-pin-snapshot", "live-pin-verify", "live-project-identity"},
    ["gameplay.live"] = {"live-normalize", "live-rejoin-review", "live-gameplay-review", "live-compare"},
    ["rendering.live"] = {"live-performance", "live-frames", "live-rendering-review"}
}

local function providers(ctx, declared)
    local l, file = ctx.layout, "tools/pipeline/core/launch.lua"
    local source = l.source(ctx, file)
    l.pattern(source, "function%s+run%s*%(", file)
    l.contains(source, 'public[ctx.command] and "launch.public"', file)
    l.contains(source, 'or providers[ctx.command]', file)
    l.contains(source, 'module.run(ctx, flags, subject)', file)
    local public = assert(source:match("local public%s*=%s*(%b{})"), "Missing public launch routes")
    local routes = assert(source:match("local providers%s*=%s*(%b{})"), "Missing launch providers")
    local names, expected, actual = {}, {}, {}
    for target, commands in pairs(live) do
        for _, name in ipairs(commands) do
            table.insert(names, name)
            table.insert(expected, name .. "=" .. target)
        end
    end
    for name in public:gmatch('%["(live%-[^"]+)"%]%s*=%s*true') do
        table.insert(actual, name .. "=launch.public")
    end
    for name, target in routes:gmatch('%["(live%-[^"]+)"%]%s*=%s*"([^"]+)"') do
        table.insert(actual, name .. "=" .. target)
    end
    l.same(names, declared, "live command")
    l.same(expected, actual, "live command target")
    local session = "tools/pipeline/domains/launch/session.lua"
    local provider = "tools/pipeline/domains/daybreak/launch.lua"
    local launch = l.source(ctx, session)
    l.contains(launch, 'local pcall = import("lib.lua.pcall", {anonymous=true})', session)
    l.pattern(launch, 'local adapter = path%.join%(ctx%.root,"tools/pipeline/domains/daybreak/launch%.lua"%)%s+' ..
        'if not os%.isfile%(adapter%) or os%.islink%(adapter%) then%s+' ..
        'refuse%(ctx,"Reviewed Daybreak connection, role admission and observation provider unavailable"%)%s+end%s+' ..
        'local owner = import%("tools%.pipeline%.domains%.daybreak%.launch",opts%)%s+' ..
        'local prepare, trial, trial_data = owner%.prepare%s+' ..
        'if ctx%.steady_initial_window_entry~=nil then%s+' ..
        'prepare=import%("tools%.pipeline%.domains%.daybreak%.steady_initial_entry",opts%)%.select_prepare%(ctx,mode,owner%)%s+' ..
        'end%s+if mode == "ContactDenial" then', session)
    local contact, trial = launch:match('if mode == "ContactDenial" then%s+(prepare = owner%.prepare_contact.-)' ..
        'elseif input%.trial then%s+(prepare = owner%.prepare_trial.-)' ..
        'end%s+assert%(type%(prepare%) == "function", "Missing reviewed session provider"%)')
    assert(contact and trial, "Missing exact ContactDenial or trial provider selection")
    l.pattern(contact, '^prepare = owner%.prepare_contact%s+if type%(prepare%) ~= "function" then%s+' ..
        'refuse%(ctx,"ContactDenial is held pending the original fixture and observation owner release%."%)%s+end', session)
    l.pattern(contact, 'trial_data = input%.contact%.data%s*$', session)
    l.pattern(trial, '^prepare = owner%.prepare_trial%s+if type%(prepare%) ~= "function" then%s+' ..
        'refuse%(ctx,"Supplemental gameplay collection awaits the reviewed Daybreak selected startup provider"%)%s+end%s+' ..
        'trial = import%("tools%.pipeline%.domains%.launch%.trial_session",opts%)%s+' ..
        'trial_data = trial%.codec%(import%("tools%.pipeline%.core%.data",opts%)%)%s*$', session)
    l.pattern(launch, 'local deadline = os%.mclock%(%) %+ timeout%s+' ..
        'record%.phase = "approved%-session%-preparation"%s+local function session%(%)', session)
    l.pattern(launch, 'local ok, provider = pcall%s*%(%s*prepare%s*,%s*ctx%s*,%s*input%s*,%s*flags%s*,%s*deadline%s*,%s*trial_data%s*%)%s+' ..
        'if not ok or type%(provider%) ~= "table" then%s+record%.reviewedSessionInputs = reviewed_inputs%s+' ..
        'record%.failureCode = record%.failureCode or reason_codes%.code%(ctx%.launch_failure or provider%)%s+' ..
        'refuse%(ctx,"Approved session preparation failed"%)', session)
    -- Only these two modes have no session collection to hand to the publisher.
    l.pattern(launch, 'return roles%.supervise%(ctx,process,input,provider,deadline,%s*' ..
        'mode ~= "PendingConnection" and mode ~= "Steady"%)%s+end', session)
    assert(not launch:find('%f[%w_.]prepare%s*%(') and
           not launch:find('owner%s*%.%s*prepare[%w_]*%s*%('), "Unprotected session provider call")
    local adapter = l.source(ctx, provider)
    l.pattern(adapter, 'function prepare%s*%(ctx,input,flags,deadline%)', provider)
    l.pattern(adapter, 'function prepare_contact%s*%(ctx,input,flags,deadline,data%)', provider)
    l.pattern(adapter, 'function prepare_trial%s*%(ctx,input,flags,deadline,data%)', provider)
    for target in pairs(live) do
        local domain = "tools/pipeline/domains/" .. target:gsub("%.", "/") .. ".lua"
        l.pattern(l.source(ctx, domain), "function%s+run%s*%(", domain)
    end
end

local function closure(ctx)
    local suite = ctx.registry.read(path.join(ctx.root, "tools/tests/suites/launch-trial-closure"))
    local selectors = {}
    for index, entry in ipairs(suite.cases) do
        if index == 18 then
            for _, part in ipairs({"sources", "occurrences", "joint", "pair", "terminal", "retained", "baselines"}) do
                table.insert(selectors, "gameplay-trial-" .. part)
            end
        end
        table.insert(selectors, suite.name .. "/" .. entry.id)
    end
    if #selectors ~= 36 or selectors[25] ~= "launch-trial-closure/zero-positive-descriptor" then
        raise("The trial closure boundary after the first 17 controls changed")
    end
    return selectors
end

function check(ctx, row, work_dir)
    local l, dispatch = ctx.layout, ctx.layout.dispatch(ctx)
    local options = l.source(ctx, "tools/pipeline/core/command_options.lua")
    local declared = {}
    local rules = assert(options:match("local live%s*=%s*{(.-)\n}"), "Missing live argument table")
    for name in rules:gmatch('%["(live%-[^"]+)"%]%s*=') do table.insert(declared, name) end
    providers(ctx, declared)
    l.pattern(dispatch, 'if cmd:match%("%^live%%%-"%) then%s+options%.check_live%(cmd, flags, subject%)', "core.commands")
    l.pattern(dispatch, 'flags%["compact%-role%-publication%-sha256"%]%s*=%s*options%.compact_digest%(compact%)%s+end%s+invoke%(ctx, "launch", flags, subject%)', "core.commands")
    l.contains(dispatch, "ctx.args = options.argv(flags, subject)", "core.commands")
    l.contains(dispatch, "module.run(ctx)", "core.commands")
    local expected, commands = {"test-live-trial-rust", "test-live-trial-closure"}, {}
    for name in pairs(targets) do table.insert(expected, name) end
    for _, name in ipairs(ctx.inventory.Commands.Xmake) do
        if name:match("^test%-live%-") then table.insert(commands, name) end
    end
    l.same(expected, commands, "fixture command")

    -- Only call the selector branch. Check the branch and keys first so an
    -- unregistered command cannot fall through to native dispatch.
    local aliases = assert(dispatch:match("local aliases%s*=%s*{(.-)\n}"), "Missing fixture alias table")
    local routed = {"test-live-trial-rust", "test-live-trial-closure"}
    for name in aliases:gmatch('%["(test%-live%-[^"]+)"%]%s*=') do table.insert(routed, name) end
    l.same(expected, routed, "fixture alias")
    l.pattern(dispatch, 'if aliases%[cmd%] or cmd == "test%-live%-trial%-rust" or cmd == "test%-live%-trial%-closure" then%s+return alias%(ctx, flags, subject%)', "core.commands")
    local api = import("core.commands", {rootdir=path.join(ctx.root, "tools/pipeline"), anonymous=true})
    local suites = ctx.registry.discover(ctx.root)
    local function selection(name, wanted, role)
        -- Check the pinned-tool selector path without needing an external driver.
        local request = {root=ctx.root, command=name, inputs={}, offline=true, can_execute=true,
                         host="windows", target="windows", host_arch="x86_64", target_arch="x86_64"}
        local selected = api.route(request, {offline=true}, role, false)
        if type(selected) ~= "table" or table.concat(selected, ",") ~= table.concat(wanted, ",") then
            raise("Unexpected fixture dispatch for %s", name)
        end
        if role then
            local inputs = request.inputs["launch-trial-rust"]
            if inputs.Role ~= role or inputs.Offline ~= true then raise("Trial role differs for %s", role) end
        end
        ctx.registry.select_cases(suites, selected)
    end
    for name, wanted in pairs(targets) do selection(name, wanted) end
    selection("test-live-trial-closure", closure(ctx))
    for _, role in ipairs({"client", "server", "incompatible-client"}) do
        selection("test-live-trial-rust", {"launch-trial-rust"}, role)
    end
    return true
end
