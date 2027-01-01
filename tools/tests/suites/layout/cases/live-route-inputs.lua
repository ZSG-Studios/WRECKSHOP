-- Repository paths of every fixed module a source in the `home` domain imports.
-- A name built at run time ends in a dot here and is left to its own caller.
local function imports(source, file, home)
    local owners = {}
    for name, after in source:gmatch('import%s*%(%s*"([%w_%.]+)"()') do
        if name:find("^tools%.") then
            if not name:find("%.$") then table.insert(owners, (name:gsub("%.", "/")) .. ".lua") end
        elseif not name:find("^lib%.") and not name:find("^core%.") then
            local root = source:match("^%s*,%s*{%s*rootdir%s*=%s*(.-)%s*,%s*anonymous", after)
            -- `dir` is the gameplay folder that gameplay/live.lua passes to contact_review.
            local folder = root == "os.scriptdir()" and home or
                root and (root:match('^path%.join%(os%.scriptdir%(%),"%.%./([%w_/]+)"%)$') or
                          root:match('^path%.join%(ctx%.root,"tools/pipeline/domains/([%w_/]+)"%)$') or
                          root:match('^path%.join%(dir,"([%w_/]+)"%)$') and "gameplay/" .. root:match('"([%w_/]+)"'))
            if not folder then raise("Unread import root for %s in %s", name, file) end
            table.insert(owners, "tools/pipeline/domains/" .. folder .. "/" .. name .. ".lua")
        end
    end
    return owners
end

function check(ctx, row, work_dir)
    -- Authored scenarios, plans, route decisions, receipts and closure evidence.
    for _, file in ipairs({
        "gameplay/plan/stock.json", "gameplay/plan/display.json", "gameplay/compare/checkpoints.json",
        "gameplay/plan/settings.lua", "gameplay/plan/materialize.lua",
        "gameplay/plan/checks.lua", "gameplay/plan/receipt.json", "gameplay/plan/pins.json",
        "gameplay/plan/full.lua", "gameplay/plan/bridge.lua", "gameplay/plan/annotation.json",
        "gameplay/contact/checks.lua", "gameplay/contact/lifecycle.lua", "gameplay/contact/live.lua",
        "gameplay/contact/normalize.lua", "gameplay/contact/order.lua",
        "gameplay/contact/physical.lua", "gameplay/contact/pin.lua",
        "gameplay/contact/plan.lua", "gameplay/contact/presenter.lua", "gameplay/contact/vector.json",
        "gameplay/contact/review.lua",
        "gameplay/session/identity.lua", "gameplay/session/sources.lua",
        "gameplay/session/rejoin_collection.lua", "gameplay/session/rejoin_observer.lua",
        "gameplay/session/rejoin-plans.json", "gameplay/session/crash-rejoin-inside-timeout.json",
        "gameplay/session/denial_receipts.lua", "gameplay/session/denial_workers.lua", "gameplay/session/workers.lua",
        "gameplay/session/viewer_application.lua", "gameplay/session/viewer_contact.lua", "gameplay/session/viewer_review.lua",
        "gameplay/trial/selected_row.lua", "launch/trial_acceptance.lua", "gameplay/trial/binding.lua", "gameplay/trial/checks.lua", "gameplay/trial/closed.lua",
        "gameplay/trial/evidence.lua", "gameplay/trial/live.lua", "gameplay/trial/workers.lua",
        "launch/contact.lua", "launch/contact_clock.lua", "launch/contact_closure.lua",
        "launch/contact_inputs.lua", "launch/contact_lifetimes.lua",
        "daybreak/contact_startup.lua", "daybreak/contact_originals.lua",
        "daybreak/contact_review.lua", "daybreak/contact_reads.lua",
        "gameplay/trial/common.lua", "gameplay/trial/disk.lua", "gameplay/trial/ledger.lua",
        "gameplay/trial/pair.lua", "gameplay/trial/projection.lua", "gameplay/trial/finish.lua",
        "launch/trial_session.lua", "launch/trial_baselines.lua", "launch/trial_routing.lua",
        "launch/trial_authority.lua", "launch/trial_closure.lua", "launch/status.lua", "launch/process.lua",
        "launch/session.lua", "launch/capture.lua", "launch/pins.lua", "build/private_files.lua",
        "daybreak/launch.lua", "daybreak/plan.lua", "daybreak/outcomes.lua", "daybreak/connection.lua", "daybreak/control_window.lua", "daybreak/rejoin_window.lua", "daybreak/early_ticket.lua",
        "daybreak/observations.lua", "daybreak/frames.lua", "daybreak/barrier_evidence.lua",
        "daybreak/full.lua", "daybreak/full_io.lua", "daybreak/native/src/full_data.rs",
        "daybreak/pipe_drain.lua",
        "daybreak/protocol.lua", "daybreak/rejoin.lua", "daybreak/session_order.lua",
        "daybreak/worker_completion.lua", "daybreak/native/Cargo.toml", "daybreak/native/Cargo.lock",
        "daybreak/native/src/main.rs", "daybreak/native/src/macos.rs", "daybreak/native/src/stdio.rs",
        "rendering/full_display_input.lua"
    }) do
        local owner = "tools/pipeline/domains/" .. file
        ctx.layout.source(ctx, owner)
        if file:match("%.json$") then ctx.data.read(path.join(ctx.root, owner)) end
    end
    -- Read the fixed module imports of the provider and of the two launch sources
    -- that load it as text. Never invoke a live adapter.
    local found = {}
    local sources = os.files(path.join(ctx.root,"tools/pipeline/domains/daybreak/*.lua"))
    table.join2(sources, path.join(ctx.root,"tools/pipeline/domains/launch/live_roles.lua"),
        path.join(ctx.root,"tools/pipeline/domains/launch/session.lua"))
    for _, file in ipairs(sources) do
        local source = ctx.layout.source(ctx, path.relative(file,ctx.root))
        for _, owner in ipairs(imports(source, file, path.filename(path.directory(file)))) do
            ctx.layout.source(ctx, owner)
            found[owner] = true
        end
    end
    for _, owner in ipairs({"daybreak/path_guard.lua", "daybreak/paired_ready.lua", "gameplay/session/sources.lua",
                            "gameplay/contact/plan.lua", "launch/process.lua", "launch/reason.lua",
                            "launch/native/holder.lua"}) do
        assert(found["tools/pipeline/domains/" .. owner], "Import form no longer read: " .. owner)
    end
    -- A deleted module and an unread root form must both refuse.
    local pcall = import("lib.lua.pcall", {anonymous=true})
    local absent = imports('import("absent_module",{rootdir=os.scriptdir(),anonymous=true})', "control", "daybreak")
    assert(#absent == 1 and absent[1] == "tools/pipeline/domains/daybreak/absent_module.lua")
    local read, missing = pcall(ctx.layout.source, ctx, absent[1])
    assert(not read and tostring(missing):find("Missing source file",1,true), "missing relative import accepted")
    local known, unread = pcall(imports, 'import("path_guard",{rootdir=elsewhere,anonymous=true})', "control", "daybreak")
    assert(not known and tostring(unread):find("Unread import root",1,true), "unread import root accepted")
    -- A literal domain folder under ctx.root resolves. Any other ctx.root path is refused.
    local literal = imports('import("holder",{rootdir=path.join(ctx.root,"tools/pipeline/domains/launch/native"),anonymous=true})',
                            "control", "daybreak")
    assert(#literal == 1 and literal[1] == "tools/pipeline/domains/launch/native/holder.lua",
           "literal ctx.root import misread")
    for _, other in ipairs({'path.join(ctx.root,"tools/pipeline/core")',
                            'path.join(ctx.root,"tools/pipeline/domains/"..folder)'}) do
        local passed, why = pcall(imports, 'import("holder",{rootdir=' .. other .. ',anonymous=true})', "control", "daybreak")
        assert(not passed and tostring(why):find("Unread import root",1,true), "accepted import root " .. other)
    end
    return true
end
