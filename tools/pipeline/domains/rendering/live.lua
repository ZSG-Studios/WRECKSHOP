-- Offline readers selected by core/launch.lua. Never starts a client, server or GPU session.

-- The operator supplies the binding digest. The evidence owner checks it before
-- and after the analyzer, so never read it from the binding being reviewed.
local function review(ctx, flags, kind)
    local evidence = import("evidence", {rootdir=path.join(ctx.root, "tools/pipeline/domains/rendering"), anonymous=true})
    ctx.launch_record.phase = "rendering-review"
    local receipt = evidence.review(ctx, kind, flags["review-input"], flags["review-input-sha256"]:upper())
    ctx.launch_record.reviewInputSha256 = receipt.sourceSha256
    ctx.launch_record.evidenceSha256 = receipt.sha256
    ctx.launch_record.phase = "rendering-reviewed"
    return true
end

local function review_cadence(ctx, runner, subject)
    assert(ctx.host == "windows" and ctx.target == "windows"
        and ctx.host_arch == "x86_64" and ctx.target_arch == "x86_64",
        "Steady OS cadence review requires offline Windows x64")
    local expected,binding = subject:match("^steady%-os%-cadence:v1:(%x+):(.+)$")
    assert(expected and #expected == 64, "Expected cadence subject v1 and independent SHA-256")
    expected = expected:upper()
    assert(binding:match("^%a:[/\\]") and path.is_absolute(binding)
        and not binding:find("$(",1,true)
        and not (binding:gsub("\\","/") .. "/"):find("/../",1,true),
        "Expected an absolute cadence binding path without traversal")
    local source = path.normalize(binding)
    assert(#source < 260, "Cadence binding path exceeds Windows budget")
    local function check_binding()
        local current = source
        while current and current ~= "" do
            assert(not os.islink(current), "Linked steady-os-cadence binding path")
            local parent = path.directory(current)
            if parent == current then break end
            current = parent
        end
        assert(os.isfile(source) and hash.sha256(source):upper() == expected,
            "Changed or unavailable steady-os-cadence binding")
    end
    assert(not ctx.cancelled(), "Cancelled before steady-os-cadence review")
    check_binding()
    local work = path.join(ctx.work_dir, "rendering-steady-os-cadence")
    assert(not os.exists(work) and not os.islink(work), "Existing cadence evidence directory")
    os.mkdir(work)
    ctx.launch_record.phase = "steady-os-cadence-prepare"
    -- The existing live-performance parser accepts no --offline flag.
    -- The explicit cadence reader uses the offline analyzer build and closed evidence only.
    local offline = {}
    for key,value in pairs(ctx) do offline[key] = value end
    offline.offline = true
    local exe = runner.analyzer(offline, work)
    assert(not ctx.cancelled(), "Cancelled before steady-os-cadence correlation")
    check_binding()
    local output = path.join(work,"cadence.json")
    local stdout,stderr = path.join(work,"cadence.stdout"),path.join(work,"cadence.stderr")
    for _,file in ipairs({output,stdout,stderr}) do
        assert(not os.exists(file) and not os.islink(file), "Existing cadence output")
        assert(#file < 260, "Cadence output path exceeds Windows budget")
    end
    local build = import("tools.pipeline.domains.build.process", {rootdir=ctx.root, anonymous=true})
    local readerSha = hash.sha256(exe):upper()
    ctx.launch_record.phase = "steady-os-cadence-review"
    local status = build.guarded(ctx.host, function()
        local code = os.execv(exe, {"--steady-os-cadence",source,expected,output},
            {try=true,curdir=ctx.root,stdout=stdout,stderr=stderr})
        return code
    end)
    local record = ctx.launch_record
    record.renderingEvidenceScope = "steady-os-presentation-pair"
    record.ordinaryCredit,record.physicalTimingCredit = false,false
    record.reviewInputSha256,record.cadenceReaderSha256,record.cadenceReaderExit = expected,readerSha,status
    for key,file in pairs({cadenceStdoutSha256=stdout,cadenceStderrSha256=stderr,evidenceSha256=output}) do
        if os.isfile(file) and not os.islink(file) then record[key] = hash.sha256(file):upper() end
    end
    assert(not ctx.cancelled(), "Cancelled after steady-os-cadence correlation")
    check_binding()
    assert(hash.sha256(exe):upper() == readerSha, "Cadence reader changed")
    assert(status == 0 and record.cadenceStdoutSha256 and record.cadenceStderrSha256
        and record.evidenceSha256 and os.filesize(output) > 0,
        "Steady OS cadence correlation failed or missed original evidence")
    local data = import("tools.pipeline.core.data", {rootdir=ctx.root,anonymous=true})
    local report = data.read(output)
    assert(data.is_object(report) and report.scope == record.renderingEvidenceScope
        and type(report.bindingSha256) == "string" and report.bindingSha256:upper() == expected
        and report.inputToVisible == "Unavailable" and data.is_array(report.clients) and #report.clients == 2,
        "Wrong steady OS cadence receipt")
    local a,b = report.clients[1],report.clients[2]
    assert(data.is_object(a) and data.is_object(b) and a.role == "A" and b.role == "B",
        "Wrong cadence client roster")
    record.cadenceRoleVerdicts = {A=a.verdict,B=b.verdict}
    assert(hash.sha256(output):upper() == record.evidenceSha256
        and hash.sha256(stdout):upper() == record.cadenceStdoutSha256
        and hash.sha256(stderr):upper() == record.cadenceStderrSha256,
        "Cadence output or original streams changed")
    if a.verdict ~= "Pass" or b.verdict ~= "Pass" then
        ctx.launch_failure = "Steady OS cadence evidence incomplete or failed"
        raise("%s",ctx.launch_failure)
    end
    record.phase = "steady-os-cadence-reviewed"
    return true
end

function run(ctx, flags, subject)
    if ctx.command == "live-rendering-review" then return review(ctx, flags, subject) end
    local runner = import("runner", {rootdir=path.join(ctx.root, "tools/pipeline/domains/rendering"), anonymous=true})
    assert(type(subject) == "string" and subject:match("%S"), "Missing original rendering evidence")
    local frame = ctx.command == "live-frames"
    assert(frame or ctx.command == "live-performance", "Unexpected rendering command")
    if not frame and (subject == "steady-os-cadence" or subject:match("^steady%-os%-cadence:")) then
        return review_cadence(ctx,runner,subject)
    end
    local args = {"--" .. ctx.command, ctx.work_dir, path.absolute(subject, ctx.root)}
    -- A directory is a closed Steady run: derive its manifest and grade nothing.
    local derived = not frame and os.isdir(args[3])
    if derived then args[1] = "--steady-manifest" end
    if frame then
        local roles = {Blank=true, A=true, B=true, BClean=true, BCrash=true}
        local role = flags.role or "Blank"
        assert(roles[role], "Invalid launcher role")
        table.insert(args, role)
    end
    ctx.launch_record.phase = "rendering-prepare"
    local exe = runner.analyzer(ctx, ctx.work_dir)
    assert(not ctx.cancelled(), "Cancelled before evidence review")
    ctx.launch_record.phase = "rendering-review"
    local build = import("tools.pipeline.domains.build.process", {rootdir=ctx.root, anonymous=true})
    local code = build.guarded(ctx.host, function()
        local status = os.execv(exe, args, {curdir=ctx.root, try=true})
        return status
    end)
    local receipt = path.join(ctx.work_dir, derived and "timing-manifest.json" or "evidence.json")
    if code ~= 0 or not os.isfile(receipt) then
        ctx.launch_failure = ctx.command .. " evidence incomplete or failed"
        raise("%s", ctx.launch_failure)
    end
    -- A derived manifest is not a verdict, so it takes its own key and phase.
    ctx.launch_record[derived and "manifestSha256" or "evidenceSha256"] = hash.sha256(receipt):upper()
    ctx.launch_record.phase = derived and "rendering-manifest-derived" or "rendering-reviewed"
    return true
end
