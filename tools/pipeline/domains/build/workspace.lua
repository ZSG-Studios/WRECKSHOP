local function lane(ctx,name)
    return import("tools.pipeline." .. name,{rootdir=ctx.root,anonymous=true})
end

function list(ctx)
    local catalog = lane(ctx,"core.data").read(path.join(ctx.root,"tools/pipeline/domains/build/catalog.json"))
    assert(catalog.schema == 1 and #catalog.Targets == 9,"unexpected addon catalog")
    for _,row in ipairs(catalog.Targets) do print("%s  %s  %s  %s",row.Id,row.Name,row.Tool,row.Profile) end
    return catalog.Targets
end

function arguments(test,steam)
    local args = {test and "test" or "build","--workspace"}
    local catalog = {"run","--quiet","--locked","-p","wreckshop"}
    if steam then
        table.join2(args,{"--features","wreckshop/steam"})
        table.join2(catalog,{"--features","steam"})
    end
    table.join2(args,{"--locked","--offline"})
    table.join2(catalog,{"--offline","--","--catalog"})
    return args,catalog,steam and "default,steam" or "default"
end

function products(e,entry,lookup)
    lane(e,"domains.build.proof").artifacts(entry.build,{"wreckshop","wreckshop-worker","wreckshop-dotnet-pack"},lookup)
end

local function artifact_path(ctx,absolute,output)
    local name = path.relative(absolute,output):gsub("\\","/")
    assert(not path.is_absolute(name) and not name:find("..",1,true),"harness outside selected output " .. name)
    local rel = path.relative(absolute,ctx.data_root or path.join(ctx.root,".data")):gsub("\\","/")
    assert(not path.is_absolute(rel) and not rel:find("..",1,true),"unexpected harness location " .. rel)
    return rel
end

local function harnesses(ctx,e,stderr)
    local artifacts,paths = {},{}
    for line in stderr:gmatch("[^\r\n]+") do
        local file = line:match("^%s*Running .-%((.+)%)%s*$")
        if file then
            local absolute = path.absolute(file,ctx.root)
            local name = path.filename(absolute)
            assert(not artifacts[name],"duplicate test artifact " .. file)
            paths[name] = artifact_path(ctx,absolute,e.output)
            artifacts[name] = e.files.file_hash(absolute)
        end
    end
    assert(not table.empty(artifacts),"Cargo named no test binary")
    return artifacts,paths
end

local function rustc_version(e)
    return e.invoke(e,e.rustc,{"--version"}):match("[^\r\n]+")
end

function versions(ctx,e,entry)
    lane(ctx,"domains.build.installation").verify(e,false,{rust=true,zig=true})
    entry.build.compiler = rustc_version(e)
    entry.build.linker = e.invoke(e,e.lld,{"-flavor","gnu","--version"}):match("[^\r\n]+")
    lane(ctx,"domains.build.proof").require_tools(entry.build,true)
    entry.required = {"compiler","linker","artifacts"}
end

function publish_helper(files,entry,work,product,verify)
    local receipt
    files.publish_set({product},work,function ()
        receipt = verify(product.destination)
    end)
    entry.build.privateHelper = receipt
end

local function workspace(ctx,e,entry,work,logs,inventory)
    local test = ctx.command == "test"
    local args,catalog,features = arguments(test,ctx.inputs.steam)
    entry.command,entry.build.features = table.join({"cargo"},args),features
    entry.inputPaths = {"Cargo.toml","Cargo.lock",".cargo","engine","game","tools/addons/dotnet/pack",
        "tools/pipeline/core","tools/pipeline/domains/build","tools/pipeline/backends/"..ctx.host,"tools/tests/expected.json","xmake.lua",
        "tools/pipeline/domains/daybreak/native","addons","experiences"}
    if test then
        table.join2(entry.inputPaths,{"tools/pipeline/domains/verification/discovery/cargo.lua",
            "tools/pipeline/domains/verification/discovery/fixture.lua"})
    end
    entry.inputs = e.files.snapshot(ctx.root,entry.inputPaths)
    versions(ctx,e,entry)
    local cargo = lane(ctx,"domains.build.cargo")
    entry.stage = ctx.command
    if ctx.slot then
        assert(e.private_slot,"missing authenticated workspace driver")
        e.private_slot.start(entry,work,logs)
    end
    local out,err = cargo.invoke(ctx,e,args,{stdout=path.join(logs,ctx.command..".log"),stderr=path.join(logs,"cargo.stderr"),
        envs={BEVY_ASSET_ROOT=work},exited=function(code) entry.exitCode=code end})
    if not test then
        products(e,entry,function(name)
            local file = path.join(e.output,"debug",name..e.exe_suffix)
            if os.isfile(file) and os.filesize(file)>0 then return e.files.file_hash(file) end
        end)
        if ctx.slot then
            entry.stage = "private-files-package"
            e.private_slot.publish(entry)
        else
            local private = lane(ctx,"domains.build.private_files")
            local helper = private.prepare(ctx,e)
            local product = private.product(helper,path.join(e.output,"debug"))
            publish_helper(e.files,entry,work,product,function (destination)
                return private.verify(ctx,e,destination,helper.receipt)
            end)
        end
        entry.skipped = {{what="tests",reason="build only"}}
        return
    end
    local parser = lane(ctx,"domains.verification.discovery.cargo")
    local verdict = parser.verdict(err.."\n"..out,parser.names(inventory,ctx.host,false),inventory.IgnoredTests,entry.exitCode)
    entry.counts,entry.skipped = verdict.counts,verdict.skipped
    entry.logs = {stdout=e.files.file_hash(path.join(logs,"test.log")),stderr=e.files.file_hash(path.join(logs,"cargo.stderr"))}
    entry.build.artifacts,entry.build.artifactPaths = harnesses(ctx,e,err)
    entry.build.privateHelper = assert(e.private_test,"missing workspace private-files handoff")
    if ctx.slot then e.private_slot.record_test(entry) end
    assert(#verdict.problems == 0,table.concat(verdict.problems,"\n"))
    entry.stage = "catalog"
    local listing = cargo.invoke(ctx,e,catalog,{envs={BEVY_ASSET_ROOT=work},stdout=path.join(logs,"catalog.log")})
    assert(listing:gsub("\r\n","\n"):gsub("\n$","") == table.concat(inventory.Catalog,"\n"),"unexpected test catalog")
end

local function groups(ctx)
    local selection = ctx.server_selection or lane(ctx,"core.server_selection").select_groups(ctx.root,ctx.subject)
    assert(selection.selector == ctx.subject and #selection.filters > 0,"mismatched server group selection")
    local selectors,grouped,counts = {},{},{}
    local spec = lane(ctx,"core.data").read(path.join(ctx.root,"tools/tests/server-groups.json"))
    for _,group in ipairs(spec.groups) do counts[group.name]=group.count end
    local first = 1
    for name in selection.selector:gsub("^focused%+",""):gmatch("[^+]+") do
        grouped[name] = {}
        for i=first,first+counts[name]-1 do table.insert(grouped[name],(assert(selection.filters[i]))) end
        first = first+counts[name]
        table.insert(selectors,name)
    end
    assert(first == #selection.filters+1,"server group sizes changed during selection")
    return selection.subject,{groups=grouped,selectors=selectors},selection.filters
end

local function server(ctx,e,entry,work,logs,selection,ordered)
    local data = lane(ctx,"core.data")
    local dir = path.join(ctx.root,"tools/tests/suites/native-rust-server")
    local suite = data.read(path.join(dir,"suite.json"))
    local index,rows = {},{}
    for _,item in ipairs(suite.cases) do
        local row = data.read(path.join(dir,item.file))
        assert(item.id == row.id and not index[row.filter],"wrong registered server case")
        row.file = item.file
        index[row.filter] = row
    end
    for _,filter in ipairs(ordered) do table.insert(rows,(assert(index[filter],"unregistered server test "..filter))) end
    entry.build.features,entry.build.role = "server, no default features","server-only test"
    entry.focused = {groups=selection.groups,selectors=selection.selectors,selected=#ordered,
        caseSha256=e.files.digest(table.concat(ordered,"\n")),logLimitBytes=4194304,outputExceeded=false}
    entry.inputPaths = {"Cargo.toml","Cargo.lock",".cargo","game","engine","addons","experiences","tools/pipeline","tools/tests/expected.json","tools/tests/server-groups.json",
                        "tools/tests/suites/native-rust-server","xmake.lua"}
    entry.inputs = e.files.snapshot(ctx.root,entry.inputPaths)
    versions(ctx,e,entry)
    local task = table.copy(ctx)
    task.name,task.scope,task.work_dir,task.suite_dir = "native-rust-server","case",work,dir
    task.backlog_env = e
    lane(ctx,"domains.backlog.rust").run_batch(task,rows,"server",nil,function(passed)
        local output = path.join(work,"native-logs/rust-server")
        local bytes = os.filesize(path.join(output,"stdout.log")) + os.filesize(path.join(output,"stderr.log"))
        entry.focused.outputExceeded = bytes > entry.focused.logLimitBytes
        assert(not entry.focused.outputExceeded and #passed == #ordered,"server log limit or count mismatch")
        local artifacts,paths,image,digest,harness_path = {},{}
        for _,row in ipairs(rows) do
            local result = data.read(path.join(work,"rust-server",row.id,"result.json"))
            assert(result.result == "pass" and result.id == row.id and result.filter == row.filter and
                   result.source == row.source and type(result.harness) == "string" and path.is_absolute(result.harness),
                   "server receipt mismatch " .. row.id)
            if not image then
                harness_path = artifact_path(ctx,result.harness,path.join(ctx.root,".data/build/native-tests",e.target_triple,"server"))
                image,digest = result.harness,e.files.file_hash(result.harness)
            end
            assert(result.harness == image and result.harness_sha256 == digest,"server harness mismatch " .. row.id)
            artifacts[row.id],paths[row.id] = digest,harness_path
        end
        entry.build.artifacts,entry.build.artifactPaths = artifacts,paths
        entry.build.privateHelper = assert(e.private_test,"missing server private-files handoff")
        entry.counts = {selected=#ordered,passed=#passed}
    end)
end

function package_cases(ctx,inventory)
    if ctx.command == "test-worker" then
        return lane(ctx,"domains.verification.discovery.cargo").names(inventory,nil,true)
    end
    if ctx.command == "test-world" then
        return {world=assert(inventory.UnitTests.world),wreckshop_world=assert(inventory.UnitTests.wreckshop_world)}
    end
    assert(ctx.command == "test-server" and ctx.host ~= "windows","unexpected native package test")
    local hosts = inventory.NativeServerUnitTestsByHost
    local key = assert(hosts and hosts[ctx.host],"no reviewed server-only test inventory for " .. ctx.host)
    local profile,rows = assert(inventory[key],"missing server-only test profile"),{}
    -- The two feature builds share the binary name. Include its common
    -- declarations, then the server groups selected by their actual cfgs.
    for _,name in ipairs(inventory.UnitTests.wreckshop) do
        if not name:match("^client::") then
            assert(name:match("^runtime::") or name:match("^shared::") or name:match("^tests::"),
                   "unclassified common test " .. name)
            table.insert(rows,name)
        end
    end
    for _,group in ipairs(profile.groups) do
        local list = inventory[group]
        assert(type(list) == "table" and #list > 0,"missing server test group " .. group)
        table.join2(rows,list)
    end
    table.join2(rows,profile.individual)
    return {wreckshop=rows}
end

function package_case_names(ctx,inventory)
    local expected, names, seen = package_cases(ctx,inventory), {}, {}
    for binary,rows in pairs(expected) do
        assert(type(rows) == "table" and #rows > 0,"missing cases for " .. binary)
        for _,name in ipairs(rows) do
            assert(type(name) == "string" and name:match("%S"),"malformed case in " .. binary)
            local id = binary .. ": " .. name
            assert(not seen[id],"duplicate package case " .. id)
            names[#names+1],seen[id] = id,true
        end
    end
    assert(#names > 0,"missing native package cases")
    table.sort(names)
    return names,expected
end

local function package_test(ctx,e,entry,logs)
    local package = ({["test-world"]="wreckshop-world",["test-worker"]="wreckshop-worker",["test-server"]="wreckshop"})[ctx.command]
    local args = {"test","--locked","--offline","--target",e.target_triple,"--target-dir",e.output,"-p",package}
    if package == "wreckshop" then table.join2(args,{"--no-default-features","--features","server"}) end
    entry.cargoCommand = table.join({"cargo"},args)
    entry.stage = ctx.command
    entry.build.features = package == "wreckshop" and "server, no default features" or "default"
    entry.inputPaths = {"Cargo.toml","Cargo.lock",".cargo","game","engine","sdk","addons","experiences",
        "tools/pipeline/core","tools/pipeline/domains/build","tools/pipeline/domains/verification/discovery/cargo.lua",
        "tools/pipeline/domains/verification/discovery/fixture.lua","tools/pipeline/backends/" .. ctx.host,
        "tools/tests/expected.json","xmake.lua"}
    if package == "wreckshop" then table.insert(entry.inputPaths,"tools/pipeline/domains/daybreak/native") end
    entry.inputs = e.files.snapshot(ctx.root,entry.inputPaths)
    local inventory = lane(ctx,"core.data").read(path.join(ctx.root,"tools/tests/expected.json"))
    local names, expected = package_case_names(ctx,inventory)
    lane(ctx,"domains.build.installation").verify(e,false,{rust=true,zig=true})
    entry.build.compiler = rustc_version(e)
    local linker = e.linker or e.lld
    local linker_args = (not e.linker or e.linker == e.lld) and {"-flavor","gnu","--version"} or {"--version"}
    entry.build.linker = e.invoke(e,linker,linker_args):match("[^\r\n]+")
    entry.build.linkerSha256 = e.files.file_hash(linker)
    lane(ctx,"domains.build.proof").require_tools(entry.build,true)
    entry.required = {"compiler","linker","artifacts"}
    local files = {stdout=path.join(logs,"cargo.stdout"),stderr=path.join(logs,"cargo.stderr")}
    local out,err,failure
    entry.logs = {}
    try {
        function()
            out,err = lane(ctx,"domains.build.cargo").invoke(ctx,e,args,{stdout=files.stdout,stderr=files.stderr,
                exited=function(code) entry.cargoExitCode,entry.exitCode = code,code end})
        end,
        catch {function(reason) failure = tostring(reason) end},
        finally {function()
            if os.isfile(files.stdout) then entry.logs.stdout = e.files.file_hash(files.stdout) end
            if os.isfile(files.stderr) then entry.logs.stderr = e.files.file_hash(files.stderr) end
        end}
    }
    if failure then raise("%s",failure) end
    assert(entry.cargoExitCode == 0 and entry.logs.stdout and entry.logs.stderr,
           "missing package Cargo terminal or logs")
    local parser = lane(ctx,"domains.verification.discovery.cargo")
    local verdict = parser.verdict(err .. "\n" .. out,expected,{},entry.exitCode)
    entry.counts,entry.skipped = verdict.counts,verdict.skipped
    assert(#verdict.problems == 0,table.concat(verdict.problems,"\n"))
    entry.build.artifacts,entry.build.artifactPaths = harnesses(ctx,e,err)
    for binary in pairs(expected) do
        local count = 0
        for image in pairs(entry.build.artifacts) do
            local stem,suffix = image:gsub("%.exe$",""):match("^(.*)%-([a-f0-9]+)$")
            if stem == binary and #suffix == 16 then count = count + 1 end
        end
        assert(count == 1,"missing or ambiguous native package harness " .. binary)
    end
    local count = 0
    for _ in pairs(expected) do count = count + 1 end
    for _ in pairs(entry.build.artifacts) do count = count - 1 end
    assert(count == 0,"unexpected native package harness")
    assert(e.files.file_hash(linker) == entry.build.linkerSha256,"linker changed during native package test")
    if package == "wreckshop" then
        entry.build.privateHelper = assert(e.private_test,"missing server private-files handoff")
    end
    entry.cases = names
    entry.caseSha256 = e.files.digest(table.concat(names,"\n"))
end

function run(ctx,e)
    local native_package = ctx.command == "test-worker" or ctx.command == "test-world" or
       (e.explicit_target and ctx.command == "test-server" and not ctx.subject)
    local data = lane(ctx,"core.data")
    local inventory = not native_package and data.read(path.join(ctx.root,"tools/tests/expected.json"))
    local subject,selection,ordered = "workspace/" .. ctx.command
    if native_package then
        assert(not ctx.subject,"native package tests do not accept a selector")
        assert(ctx.offline == true,"native package tests require offline mode")
        if ctx.command == "test-server" then subject = "workspace/test-server-ungrouped" end
    elseif ctx.command == "test-server" then
        assert(ctx.subject,"test-server requires a group")
        subject,selection,ordered = groups(ctx)
    else assert(not ctx.subject and (ctx.command=="test" or ctx.command=="build"),"unexpected workspace operation") end
    local proof = lane(ctx,"domains.build.proof")
    local claim = proof.claim(ctx,e,{subject})
    local result = proof.execute(ctx,e,claim,subject,function(entry,work,logs)
        e.files.exclusive(path.join(e.data,"locks/native-products.lock"),function()
            if native_package then package_test(ctx,e,entry,logs)
            elseif selection then server(ctx,e,entry,work,logs,selection,ordered)
            else workspace(ctx,e,entry,work,logs,inventory) end
        end)
    end)
    return proof.close(ctx,claim,result)
end
