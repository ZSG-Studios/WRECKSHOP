local function history(ctx)
    return import("tools.pipeline.domains.build.history",{rootdir=ctx.root,anonymous=true})
end

function claim(ctx,e,subjects)
    local api = history(ctx)
    local claim = api.claim(ctx,subjects,ctx.inputs.label)
    claim.subjects = subjects
    claim.data = ctx.data_root or path.join(ctx.root,".data")
    claim.head = e.invoke(e,e.git,{"rev-parse","--verify","HEAD"}):trim()
    claim.diff = import("tools.pipeline.domains.build.freshness",{rootdir=ctx.root,anonymous=true}).diff(e,ctx.root)
    return claim
end

function finish(ctx,claim)
    local keep = ctx.inputs.keep or 5
    if ctx.slot and (ctx.command == "build" or ctx.command == "test") then
        -- Keep the cold receipt and its logs while recording the warm pass.
        keep = math.max(keep,2)
    end
    return history(ctx).retain(ctx,claim.subjects,claim.run,keep)
end

function require_tools(build,linker)
    for _,field in ipairs(linker and {"compiler","linker"} or {"compiler"}) do
        local value = build[field]
        assert(type(value) == "string" and value:match("%S") and not value:match("^missing:"),
            "Receipt lacks a required field: build." .. field)
    end
end

function artifacts(build,names,lookup)
    build.artifacts = {}
    local missing = false
    for _,name in ipairs(names) do
        local value = lookup(name) or "missing: not built"
        build.artifacts[name] = value
        if not value:match("^%x+$") or #value ~= 64 then missing = true end
    end
    assert(not missing and not table.empty(build.artifacts),"Receipt lacks a required field: build.artifacts")
end

function execute(ctx,e,claim,subject,action)
    local entry = {schema=1,run=claim.run,startedAt=claim.startedAt,subject=subject,offline=ctx.offline,
        command=table.join({"xmake","ws",ctx.command},ctx.args or {},ctx.offline and {"--offline"} or {}),platform=e.target_triple,arch=ctx.host_arch,
        source={commit=claim.head,diffSha256=claim.diff},stage="prepare",exitCode=1,result="fail",
        cargoLockSha256=e.files.file_hash(path.join(ctx.root,"Cargo.lock")),
        workspaceManifestSha256=e.files.file_hash(path.join(ctx.root,"Cargo.toml")),
        build={target=e.target_triple,role=ctx.command,features=ctx.inputs.steam and "default,steam" or "default"}}
    local pin = path.join(e.backend,"rust.json")
    local packages = path.join(e.backend,"packages.json")
    entry.source.rustPinSha256 = e.files.file_hash(os.isfile(pin) and pin or path.join(e.backend,"toolchain.json"))
    entry.source.toolPinsSha256 = os.isfile(packages) and e.files.file_hash(packages) or entry.source.rustPinSha256
    local logs = path.join(claim.data,"logs",subject,claim.run)
    local work = path.join(claim.data,"testing",subject,claim.run)
    assert(not os.exists(logs) and not os.islink(logs) and not os.exists(work) and not os.islink(work),"run already owned")
    e.files.directory(work)
    e.files.directory(logs)
    e.files.write_record(path.join(logs,"started.json"),entry)
    try {
        function ()
            assert(not ctx.cancelled(),"cancelled before " .. subject)
            action(entry,work,logs)
            if entry.result ~= "blocked" then
                assert(not ctx.cancelled(),"cancelled during " .. subject)
                if entry.inputPaths then
                    local now = e.files.snapshot(ctx.root,entry.inputPaths)
                    assert(e.files.fingerprint(now) == e.files.fingerprint(entry.inputs),"inputs changed during " .. subject)
                end
                entry.exitCode,entry.result = 0,"pass"
            end
        end,
        catch {function(err)
            entry.error,entry.result = tostring(err),"fail"
            if entry.exitCode == 0 then entry.exitCode = 1 end
        end}
    }
    return history(ctx).receipt(ctx,entry)
end

function close(ctx,claim,result)
    finish(ctx,claim)
    assert(result.result == "pass",result.error or ("incomplete result for " .. result.subject))
    return result
end
