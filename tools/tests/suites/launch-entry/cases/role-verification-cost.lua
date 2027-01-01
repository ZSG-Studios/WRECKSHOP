-- Ordinary stock roles are independently verified by Build.private_role below.
-- Only compact publications intentionally bind one shared source fingerprint.
local function verify_publication_pair(server,client,compact_sha)
    assert(server.role == "server" and client.role == "client", "Crossed role cost results")
    local function pin(value)
        return type(value)=="string" and #value==64 and value:match("^[0-9A-F]+$")
    end
    assert(pin(server.inputsSha256) and pin(client.inputsSha256),"Role publication input digest missing")
    assert(server.before and client.before and pin(server.before.helperSha256) and
        server.before.helperSha256 == client.before.helperSha256,"Server and client helper inputs differ")
    if compact_sha then
        assert(server.inputsSha256 == client.inputsSha256,"Compact server and client publication inputs differ")
    end
    return true
end

-- Inert controls of the exact pair predicate used by role-verification-cost.
-- Production receipt freshness and per-role source checks remain in Build.
local function check_publication_pairs(verify,protected)
    local a,b,helper=string.rep("A",64),string.rep("B",64),string.rep("C",64)
    local function pair()
        return {role="server",inputsSha256=a,before={helperSha256=helper}},
            {role="client",inputsSha256=b,before={helperSha256=helper}}
    end
    local function refusal(server,client,compact,reason)
        local ok,err=protected(verify,server,client,compact)
        assert(not ok and tostring(err):find(reason,1,true),"Expected exact role cost refusal: "..reason)
    end
    local server,client=pair()
    assert(verify(server,client,nil)==true) -- real ordinary role-specific relation
    refusal(server,client,a,"Compact server and client publication inputs differ")
    client.inputsSha256=a
    assert(verify(server,client,nil)==true) -- equality is also valid for ordinary roles
    assert(verify(server,client,a)==true) -- compact shared relation retained
    client.before.helperSha256=b
    refusal(server,client,nil,"Server and client helper inputs differ")
    refusal(server,client,a,"Server and client helper inputs differ")
    server,client=pair()
    refusal(client,server,nil,"Crossed role cost results")
    client.inputsSha256=nil
    refusal(server,client,nil,"Role publication input digest missing")
    server,client=pair()
    assert(verify(server,client,nil)==true)
    return true
end

function check(ctx,row,spec,case_dir)
    assert(ctx.name == "launch-entry" and (ctx.scope == "case" or ctx.scope == "suite") and ctx.offline == true and
        ctx.host == "windows" and ctx.target == "windows" and ctx.host_arch == "x86_64" and
        ctx.target_arch == "x86_64" and not ctx.slot and not ctx.data_root and
        not os.getenv("WRECKSHOP_VALIDATION_SLOT"), "Role cost requires primary offline Windows x86_64")
    assert(row.id == "role-verification-cost" and spec.id == row.id and
        spec.kind == "reviewed-role-verification-cost", "Wrong role cost input")
    local compact_sha = ctx.compact_role_publication_sha256
    if compact_sha ~= nil then
        assert(ctx.scope == "case" and type(compact_sha) == "string" and
            #compact_sha == 64 and compact_sha:match("^[0-9A-F]+$"),
            "Expected an explicit compact publication SHA-256 for the focused role cost case")
    end
    local opts = {rootdir=ctx.root,anonymous=true}
    local protected=import("lib.lua.pcall",{anonymous=true})
    check_publication_pairs(verify_publication_pair,protected)
    local build = import("tools.pipeline.core.build",opts)
    local process = import("tools.pipeline.domains.launch.process",opts)
    local reference = import("tools.pipeline.domains.build.files",opts)
    local data = import("tools.pipeline.core.data",opts)
    local bytes = import("core.base.bytes",{anonymous=true})
    local job = table.copy(ctx)
    job.work_dir,job.launch_record = case_dir,{processes=data.array()}
    local expected_hashes, hash_timings = {}, {}
    local function observe_hash(file,sample)
        if not expected_hashes[file] then return end
        assert(type(sample) == "table" and hash_timings[file] == nil,
            "Missing or repeated scoped role hash timing")
        local timing = {}
        for _, field in ipairs({"preMs","openMs","waitMs","returnMs","postMs"}) do
            local value = sample[field]
            assert(type(value) == "number" and value >= 0 and value < math.huge,
                "Invalid scoped role hash timing: " .. field)
            timing[field] = value
        end
        hash_timings[file] = timing
    end
    local env = process.prepare_role_hashing(job,observe_hash)
    assert(env.target_triple == "x86_64-pc-windows-gnullvm", "Wrong role build target")
    assert(env.role_hash_image and env.role_hash_image == env.image,
        "Prepared launch environment is missing the native role hashing supervisor")
    local role_root = path.join(env.output,"live")
    if compact_sha then role_root = path.join(role_root,"compact-dev") end
    assert(env.role_root == role_root and env.compact_role_publication_sha256 == compact_sha and
        env.exe_suffix == ".exe",
        "Role hashing root differs from the Build publication root")
    local files = env.files

    local function measure(role)
        assert(not ctx.cancelled(), "Cancelled before role verification")
        local folder = path.join(env.role_root,role)
        local program = path.join(folder,"wreckshop.exe")
        local receipt = program .. ".build.json"
        local worker = path.join(folder,"wreckshop-worker.exe")
        local helper = path.join(folder,"wreckshop-private-files.exe")
        expected_hashes[program] = true
        if role == "server" then expected_hashes[worker] = true end
        -- Pin the current receipt's parsed bytes. The operator independently
        -- compares the reported digests to its reviewed publication inputs.
        assert(os.isfile(receipt) and not os.islink(receipt), "Missing ordinary role receipt")
        local raw = assert(io.readfile(receipt,{encoding="binary"}), "Unreadable role receipt")
        local receipt_sha = hash.sha256(bytes(raw)):upper()
        local published = data.decode(raw,receipt)
        assert(published.role == role and published.trial == false and type(published.privateHelper) == "table",
            "Ordinary role publication required")
        local expected = {[program]=published.program,[receipt]=receipt_sha,[helper]=published.privateHelper.sha256}
        if role == "server" then expected[worker] = published.worker end
        local function reference_check(file)
            assert(not ctx.cancelled(), "Cancelled during publication readback")
            local sha = reference.file_hash(file)
            assert(sha == expected[file], "Role publication differs from its receipt " .. path.filename(file))
            return sha
        end
        local function readback()
            local observed = {programSha256=reference_check(program),helperSha256=reference_check(helper)}
            if role == "server" then observed.workerSha256 = reference_check(worker) end
            observed.receiptSha256 = reference_check(receipt)
            return observed
        end
        local before = readback()
        local verified = {}
        local receipt_checks = 0
        local costs = {}
        local subcalls = {}
        local function record(totals,name,elapsed)
            local component = totals[name] or {calls=0,elapsedMs=0}
            component.calls = component.calls + 1
            component.elapsedMs = component.elapsedMs + elapsed
            totals[name] = component
        end
        local function timed(name,detail,fn,...)
            local start = os.mclock()
            local result = table.pack(fn(...))
            local elapsed = os.mclock() - start
            record(costs,name,elapsed)
            if detail then record(subcalls,detail,elapsed) end
            return table.unpack(result,1,result.n)
        end

        -- Instrument only this call's dependencies. The production verifier
        -- still opens and checks all original inputs itself.
        local observed = {}
        for key,value in pairs(env) do observed[key] = value end
        local digest_kind = {[program]="programHash",[receipt]="receiptHash",[worker]="workerHash",
            [helper]="helperHash",[env.rustc]="toolchainHash",[env.linker]="toolchainHash"}
        local helper_source = path.join(job.root,"tools/pipeline/domains/daybreak/native")
        local digest_detail = {[path.join(helper_source,"Cargo.toml")]="helperManifestHash",
            [path.join(helper_source,"Cargo.lock")]="helperLockHash",
            [env.rustc]="compilerHash",[env.linker]="linkerHash"}
        observed.files = {
            file_hash=function(file)
                local sha = timed(digest_kind[file] or "otherFileHash",digest_detail[file],files.file_hash,file)
                if expected[file] then
                    assert(sha == expected[file],"Changed role publication " .. path.filename(file))
                    verified[file] = sha
                end
                if file == receipt then receipt_checks = receipt_checks + 1 end
                return sha
            end,
            snapshot=function(root,inputs)
                local name = inputs[1] == "Cargo.toml" and "roleSourceSnapshot" or "helperSourceSnapshot"
                return timed(name,nil,files.snapshot,root,inputs)
            end,
            fingerprint=function(snapshot)
                local name = snapshot["Cargo.toml"] and "roleSourceFingerprint" or "helperSourceFingerprint"
                return timed(name,nil,files.fingerprint,snapshot)
            end,
            digest=files.digest
        }
        observed.invoke = function(e,executable,argv,opt)
            local detail
            if executable == env.git and argv[#argv] == "engine" then
                if argv[4] == "diff" then detail = "engineWorktreeDiff"
                elseif argv[4] == "ls-files" and argv[5] == "-s" then detail = "engineIndex"
                elseif argv[4] == "ls-files" and argv[6] == "--others" then detail = "engineUntracked" end
            end
            return timed("engineGitCommands",detail,env.invoke,e,executable,argv,opt)
        end

        local start = os.mclock()
        local proof = build.private_role(job,observed,program,published.privateHelper.sha256)
        local elapsed = os.mclock() - start
        assert(receipt_checks == 2 and proof.receiptSha256 == receipt_sha and verified[receipt] == receipt_sha and
            verified[program] and verified[helper] == proof.sha256 and
            (role ~= "server" or verified[worker] and verified[worker] == proof.worker),
            "Role proof does not bind the current tuple")
        local role_hash_timings = {program=assert(hash_timings[program],"Missing program hash timing")}
        if role == "server" then
            role_hash_timings.worker = assert(hash_timings[worker],"Missing worker hash timing")
        end
        local after = readback()
        -- Subcalls break down existing component intervals and must not be added to them.
        local result = {role=role,elapsedMs=elapsed,components=costs,subcalls=subcalls,before=before,after=after,
            inputsSha256=published.inputsSha256,roleHashTimings=role_hash_timings,
            compactRolePublicationSha256=compact_sha}
        data.write(path.join(case_dir,role .. "-cost.json"),result)
        return result
    end

    local server = measure("server")
    local client = measure("client")
    verify_publication_pair(server,client,compact_sha)
    return {result="pass",diagnostic=ctx.diagnostic == true,target=env.target_triple,
        compactRolePublicationSha256=compact_sha,
        server=server,client=client}
end
