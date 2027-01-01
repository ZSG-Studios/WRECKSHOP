-- Command routing only. Import the selected provider after target and option checks.
local pcall = import("lib.lua.pcall", {anonymous=true})
local here = os.scriptdir()
local options = import("command_options",{rootdir=here,anonymous=true})
local data = import("data",{rootdir=here,anonymous=true})
local public = {["live-pin-snapshot"]=true, ["live-pin-verify"]=true, ["live-project-identity"]=true, ["role-graph"]=true}
local play = {["play-client"]=true, ["play-server"]=true, run=true, catalog=true}
local providers = {
    ["live-stage"]="launch.stage", ["live-session"]="launch.session", ["live-pin-capture"]="launch.session",
    ["live-normalize"]="gameplay.live", ["live-rejoin-review"]="gameplay.live",
    ["live-gameplay-review"]="gameplay.live", ["live-compare"]="gameplay.live",
    ["live-performance"]="rendering.live", ["live-frames"]="rendering.live",
    ["live-rendering-review"]="rendering.live"
}

local function parse(ctx)
    local flags, subject = {}, nil
    if ctx.offline then flags.offline = true end
    for i,arg in ipairs(ctx.args) do
        assert(type(arg) == "string" and arg:match("%S") and not arg:find("%z"), "Invalid launch argument")
        local name, value = arg:match("^%-%-([a-z0-9%-]+)=(.+)$")
        if arg == "--steam" then name, value = "steam", true end
        if name then
            assert(flags[name] == nil and (value == true or value:match("%S")), "Duplicate or blank launch option")
            flags[name] = value
        else
            assert(i == 1 and not arg:find("^%-"), "Unexpected launch argument")
            subject = arg
        end
    end
    if play[ctx.command] then
        local client, server = ctx.command == "play-client", ctx.command == "play-server"
        if client or server then
            options.restrict(ctx.command, flags, subject, client and "server-address connection-file" or "bind session-dir", "", true)
        else
            local optional = ctx.command == "catalog" and "offline steam role review-input-sha256" or "offline steam"
            options.restrict(ctx.command, flags, subject, "", optional, ctx.command == "catalog" and "optional" or false)
            assert(flags.steam == nil or flags.steam == true, "Expected a switch for --steam")
        end
    else
        options.check_live(ctx.command, flags, subject)
    end
    return flags, subject
end

local function prepare(ctx)
    local parent = ctx.root
    for _, part in ipairs({".data","validation","launch"}) do
        parent = path.join(parent,part)
        assert(not os.islink(parent), "Linked launch workspace")
        if not os.isdir(parent) then os.mkdir(parent) end
    end
    local dir = path.join(parent,hash.uuid4())
    assert(not os.exists(dir) and not os.islink(dir), "Launch workspace already exists")
    os.mkdir(dir)
    ctx.work_dir = dir
    local stop = ctx.cancelled
    ctx.cancelled = function()
        return os.exists(path.join(dir,"CANCEL")) == true or (stop ~= nil and stop() ~= false)
    end
end

function write_manifest(ctx, manifest)
    local file = path.join(ctx.work_dir,"launcher.json")
    local write = ctx.write_collection or ctx.write_prefix or data.write
    write(file,manifest)
    return hash.sha256(file):upper()
end

function run(ctx)
    local opts = {rootdir=ctx.root,anonymous=true}
    local p = import("tools.pipeline.core.platform",opts).resolve(ctx.root,ctx.host,ctx.target,ctx.host_arch,ctx.target_arch)
    assert(p.can_execute and not os.getenv("WRECKSHOP_VALIDATION_SLOT") and
           not os.getenv("WRECKSHOP_FIXTURE_RUN") and not os.getenv("WRECKSHOP_FIXTURE_TASK"),
           "Launch requires the primary workspace and native target")
    ctx.host_arch, ctx.target_arch = p.host_arch, p.target_arch
    ctx.inputs, ctx.args = ctx.inputs or {}, ctx.args or {}
    assert(public[ctx.command] or providers[ctx.command] or play[ctx.command], "Unknown launch route")
    local status = import("tools.pipeline.domains.launch.status",opts)
    local outcome = import("tools.pipeline.domains.launch.outcome",opts)
    local reason = import("tools.pipeline.domains.launch.reason",opts)
    local flags, subject
    if not public[ctx.command] then flags, subject = parse(ctx) end
    prepare(ctx)
    local record = {schema=1, command=ctx.command, host=ctx.host, target=ctx.target, arch=ctx.target_arch,
                    phase="before-launch", result="incomplete", processes=data.array()}
    ctx.launch_record,ctx.write_collection,ctx.write_prefix,ctx.launch_failure = record,nil,nil,nil
    ctx.daybreak_preparation_result,ctx.daybreak_release_result = nil,nil
    local function current()
        assert(not ctx.cancelled(), "Cancelled")
        if ctx.input_file then assert(hash.sha256(ctx.input_file) == ctx.input_digest, "Launch inputs changed") end
    end
    local ok, value = pcall(function()
        current()
        local provider = public[ctx.command] and "launch.public" or play[ctx.command] and "launch.play" or providers[ctx.command]
        local source = path.join(ctx.root,"tools/pipeline/domains", (provider:gsub("%.","/")) .. ".lua")
        if not os.isfile(source) or os.islink(source) then
            ctx.launch_failure = "Missing reviewed provider " .. provider
            raise("%s",ctx.launch_failure)
        end
        local module = import("tools.pipeline.domains." .. provider,opts)
        local results = table.pack(module.run(ctx, flags, subject))
        if results.n ~= 1 or not outcome.accepted(ctx.command,results[1],data,ctx) then
            ctx.launch_failure = "Missing or invalid result for " .. ctx.command
            raise("%s",ctx.launch_failure)
        end
        current()
        return results[1]
    end)
    if ctx.command == "live-session" then
        record.providerCleanup = status.cleanup_observation(ctx.daybreak_preparation_result,ctx.daybreak_release_result)
    end
    record.result = ok and "pass" or "fail"
    local primary
    if not ok then
        primary = ctx.launch_failure or (ctx.command .. " failed during " .. record.phase)
        -- A code set further in wins. The caught text only selects a constant.
        record.failureCode = record.failureCode or reason.code(ctx.launch_failure or value)
    end
    local first = status.publish(primary,record,function(manifest)
        return write_manifest(ctx,manifest)
    end,function(receipt)
        local write = data.write
        if ctx.write_collection and receipt.launcherSha256 then
            receipt.subject,receipt.run,receipt.mode = record.subject,record.runId,record.mode
            receipt.sessionId = record.sessionId
            receipt.evidenceLayer = record.evidenceLayer
            receipt.materializedPlan,receipt.materializedPlanSha256 = record.materializedPlan,record.materializedPlanSha256
            if record.mode == "RejoinVariant" and receipt.result == "pass" then
                receipt.coverage,receipt.skipped = record.variant,data.array()
                receipt.variantRegistrySha256 = record.variantRegistrySha256
                receipt.variantCollection,receipt.variantCollectionSha256 = record.variantCollection,record.variantCollectionSha256
            end
            write = ctx.write_collection
        end
        write(path.join(ctx.work_dir,"result.json"),receipt)
        return true
    end)
    if first then raise("%s [%s]",first,ctx.work_dir) end
    return value
end
