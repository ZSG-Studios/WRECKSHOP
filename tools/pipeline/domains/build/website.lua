-- Build exactly once for the selected website checks. Never use an earlier dist.
local ids = {"homepage","rust-guide","search-index","missing-lock-receipt"}

local function bridge(ctx)
    return import("tools.pipeline.domains.build.lifecycle_bridge", {rootdir=ctx.root})
end

local function build(ctx, native, tool, production, work, claim)
    local e = tool.env
    local node = assert(e.paths.node, "this backend needs a qualified Node installation")
    local tools = native.module(ctx, "installation").verify(e, false, {node=true})
    local exe = path.join(node, e.packages.node.Probe)
    local npm = e.binding.npm_path(node)
    local commit = e.invoke(e, e.git, {"--no-optional-locks","rev-parse","HEAD"}, {curdir=ctx.root}):trim()
    local command = {"xmake", "ws", "website"}
    for _,value in ipairs(ctx.args or {}) do table.insert(command, value) end
    if ctx.offline then table.insert(command,"--offline") end
    local evidence = import("tools.pipeline.domains.verification.discovery.evidence", {rootdir=ctx.root, anonymous=true})
    local function pin(name)
        return e.files.file_hash(e.binding.pin_file(e,name))
    end
    local result = native.invoke(ctx, tool, "site", {
        id="build", command=command, node=exe, npm=npm, work=work, claim=claim, data=e.data, production=production,
        target=e.target_triple, offline=ctx.offline == true, source={commit=commit, host=e.host,
            rustPinSha256=pin("rust"), toolPinsSha256=pin("packages"),
            diffSha256=evidence.diff(ctx.root, e.envs.GIT_CONFIG_GLOBAL),
            backend=hash.sha256(path.join(e.backend, "build.lua")), helper=tool.digest, node=tools}
    })
    assert(result.id == "build" and result.result == "pass" and os.isdir(result.dist), "missing website distribution")
    return result
end

function run(ctx)
    assert(not ctx.subject, "website takes no subject")
    local allowed = {label=true, keep=true, Fetch=true}
    for key,value in pairs(ctx.inputs) do
        assert(allowed[key] or bridge(ctx).platform_input(ctx,key,value), "unsupported website input " .. key)
    end
    local keep = ctx.inputs.keep or 5
    assert(keep >= 1 and keep <= 2147483647 and keep == math.floor(keep), "invalid website retention count")
    local native = bridge(ctx)
    local tool = native.prepare(ctx)
    local retention = table.copy(ctx)
    retention.offline = true
    retention.inputs = table.copy(ctx.inputs)
    retention.inputs.Fetch = nil
    local history = native.module(ctx, "history")
    local subjects = {"website/build"}
    local claim = history.claim(retention, subjects, ctx.inputs.label)
    local output, failure
    try {
        function() output = build(ctx,native,tool,true,nil,claim) end,
        catch {function(err) failure = tostring(err) end},
        finally {function() history.retain(retention, subjects, claim.run, keep) end}
    }
    if failure then raise("%s",failure) end
    print("Verified website in %s", output.dist)
    return output
end

function verify(ctx)
    local native, site = bridge(ctx), nil
    for key, value in pairs(ctx.inputs or {}) do
        assert(native.platform_input(ctx,key,value), "unexpected website input " .. key)
    end
    return native.cases(ctx, ids, function(tool, id, spec, work)
        spec.work = work
        if id ~= "missing-lock-receipt" then
            site = site or build(ctx, native, tool, false, ctx.work_dir)
            spec.dist = site.dist
            spec.sha256 = assert(site.artifacts[spec.file], "unrecorded website artifact")
        end
        return native.invoke(ctx, tool, "site", spec)
    end)
end
