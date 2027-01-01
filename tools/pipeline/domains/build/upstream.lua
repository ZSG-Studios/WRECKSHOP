-- Fetch is explicit. Never merge, rewrite the working tree, or adopt another remote URL.
local sources = {
    {"bevy","engine/bevy","bevyengine/bevy","main"},
    {"bevy-steamworks","engine/bevy_steamworks","HouraiTeahouse/bevy_steamworks","main"},
    {"bevy-replicon","engine/bevy_replicon","simgine/bevy_replicon","master"},
    {"lightyear","engine/lightyear","cBournhonesque/lightyear","main"},
    {"rapier","engine/rapier","dimforge/rapier","master"},
    {"wasmtime","engine/wasmtime","bytecodealliance/wasmtime","main"}
}

function run(ctx,e)
    local function git(...)
        return e.invoke(e,e.git,{"--no-optional-locks",...}):trim()
    end
    local function known(revision)
        local code
        e.invoke(e,e.git,{"rev-parse","--verify","--quiet",revision.."^{commit}"},{allow_one=true,exited=function(status) code=status end})
        return code == 0
    end
    local results = {}
    for _,row in ipairs(sources) do
        local name,dir,repository,branch = row[1],row[2],row[3],row[4]
        if not ctx.subject or ctx.subject == name then
            local function history(folder)
                return git("log","-1","--grep=^git-subtree-dir: " .. folder .. "/*$","--format=%b","HEAD")
            end
            local body = history(dir)
            if body == "" and name == "wasmtime" then
                -- Prior subtree names identify Git trailers only. No path lookup or source fallback.
                local data = import("tools.pipeline.core.data",{rootdir=ctx.root,anonymous=true})
                local provenance = data.read(path.join(ctx.root,"tools/pipeline/domains/build/provenance.json"))
                local names = provenance.wasmtime.previousSubtree
                assert(provenance.schema == 1 and provenance.wasmtime.current == dir and #names == 2
                    and names[1] == "libraries" and names[2] == name,"wrong historic subtree identity")
                body = history(table.concat(names,"/"))
            end
            local pin = ("\n"..body.."\n"):match("\ngit%-subtree%-split: ([a-f0-9]+)\r?\n")
            assert(pin and #pin == 40, "missing subtree history for " .. dir)
            local remote,url = "upstream-"..name,"https://github.com/"..repository..".git"
            if ctx.inputs.Fetch == true then
                if not ("\n"..git("remote").."\n"):find("\n"..remote.."\n",1,true) then
                    git("remote","add","--no-tags","-t",branch,remote,url)
                end
                assert(git("remote","get-url",remote) == url,"unexpected upstream for "..name)
                if not known(pin) then git("fetch","--no-tags","--no-recurse-submodules","--depth=1",remote,pin) end
                git("fetch","--no-tags","--no-recurse-submodules",remote)
            end
            local tip = git("for-each-ref","--format=%(objectname)","refs/remotes/"..remote.."/"..branch)
            local comparison = "No tracking ref"
            if tip == pin then comparison = "Matches pin"
            elseif tip ~= "" then
                comparison = "Different tip, ancestry unverified"
                if known(pin) then
                    local code
                    e.invoke(e,e.git,{"merge-base","--is-ancestor",pin,tip},{allow_one=true,exited=function(status) code=status end})
                    if code == 0 then comparison = "Imported revision is behind" end
                end
            end
            local result = {Path=dir,Pin=pin,Tracking=remote.."/"..branch,Tip=tip,Comparison=comparison,
                            RefSource=ctx.inputs.Fetch and "Fetched" or "Local cache"}
            table.insert(results,result)
            print("%s %s %s %s %s %s",dir,pin,result.Tracking,tip,comparison,result.RefSource)
        end
    end
    assert(#results > 0,"unknown upstream")
    return results
end

-- Each role checks its widest supported development feature set separately.
local checks = {
    workspace = {operation="check", scope={"--workspace"}, features="default"},
    client = {operation="check", scope={"-p","wreckshop","--all-targets","--no-default-features"},
        features="client,dev-remote,dev-dynamic-linking,steam,gameplay-trial,test-incompatible-client"},
    server = {operation="check", scope={"-p","wreckshop","--all-targets","--no-default-features"},
        features="server,gameplay-trial"},
    dev = {operation="test", scope={"-p","wreckshop"}, features="dev-remote,dev-dynamic-linking"}
}

function check(ctx, environment)
    assert(ctx.offline and not ctx.slot_fixture and table.empty(ctx.inputs) and #ctx.args == 1,
           "upstream-check requires --offline and exactly one subject")
    local selected = assert(checks[ctx.subject], "expected upstream-check workspace, client, server or dev")
    local e = environment(ctx)
    local function build(name)
        return import("tools.pipeline.domains.build." .. name,{rootdir=ctx.root,anonymous=true})
    end
    local subject = "workspace/upstream-check/" .. ctx.subject
    local target_dir = path.join(e.output,"upstream-check",ctx.subject)
    local output_lock = path.join(e.data,"locks/native-products.lock")
    local argv = table.join({selected.operation,"--locked","--offline","--target",e.target_triple,
        "--target-dir",target_dir},selected.scope)
    if ctx.subject ~= "workspace" then table.join2(argv,{"--features",selected.features}) end

    local proof = build("proof")
    local claim = proof.claim(ctx,e,{subject})
    local result = proof.execute(ctx,e,claim,subject,function(entry,work,logs)
        entry.command = {"xmake","ws","--offline","upstream-check",ctx.subject}
        entry.cargoCommand = table.join({"cargo"},argv)
        entry.cargoProgram = e.cargo
        entry.build.features = selected.features
        entry.targetDirectory,entry.outputLock = target_dir,output_lock
        local stdout,stderr = path.join(logs,"cargo.stdout"),path.join(logs,"cargo.stderr")
        entry.logFiles = {stdout=stdout,stderr=stderr}
        e.files.exclusive(output_lock,function()
            entry.inputPaths = {"Cargo.toml","Cargo.lock",".cargo","engine","game","addons","experiences",
                "tools/addons/dotnet/pack","tools/pipeline/core","tools/pipeline/domains/build",
                "tools/pipeline/domains/daybreak/native","tools/pipeline/backends/" .. ctx.host,
                "tools/tests/expected.json","xmake.lua"}
            if ctx.host == "windows" then table.insert(entry.inputPaths,"tools/windows/zig.rs") end
            entry.inputs = e.files.snapshot(ctx.root,entry.inputPaths)
            assert(entry.inputs["Cargo.lock"] == entry.cargoLockSha256 and
                entry.inputs["Cargo.toml"] == entry.workspaceManifestSha256,
                "workspace manifest or lock changed before upstream Cargo")
            -- Checks have no published artifacts; the Cargo terminal and logs
            -- are the outcome, including for the separately scoped dev tests.
            build("workspace").versions(ctx,e,entry)
            entry.required = {"compiler","linker"}
            entry.stage = "upstream-check"
            local cargo, failure = build("cargo"), nil
            entry.cargoProgramSha256 = e.files.file_hash(e.cargo)
            try {
                function()
                    cargo.invoke(ctx,e,argv,{stdout=stdout,stderr=stderr,envs={BEVY_ASSET_ROOT=work},
                        exited=function(code) entry.cargoExitCode,entry.exitCode = code,code end})
                end,
                catch {function(reason) failure = tostring(reason) end},
                finally {function()
                    entry.logs = {}
                    if os.isfile(stdout) then entry.logs.stdout = e.files.file_hash(stdout) end
                    if os.isfile(stderr) then entry.logs.stderr = e.files.file_hash(stderr) end
                end}
            }
            if failure then raise("%s",failure) end
            assert(e.files.file_hash(e.cargo) == entry.cargoProgramSha256,
                   "upstream Cargo executable changed during execution")
            assert(entry.cargoExitCode == 0 and entry.logs.stdout and entry.logs.stderr,
                   "missing upstream Cargo terminal or logs")
        end)
    end)
    print("Upstream check receipt: %s",path.join(e.data,"validation",subject,claim.run,"result.json"))
    return proof.close(ctx,claim,result)
end
