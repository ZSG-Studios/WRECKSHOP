-- Resume custody for primary registered offline verification.
local here = os.scriptdir()
local data = import("data", {rootdir=here, anonymous=true})
local registry = import("registry", {rootdir=here, anonymous=true})
local bytes = import("core.base.bytes", {anonymous=true})

local routes = {["test-batch"]=true,["test-suite"]=true,["test-case"]=true}

local function digest(value)
    return type(value) == "string" and #value == 64 and value:match("^[A-F0-9]+$") ~= nil
end

local function uuid(value)
    return type(value) == "string" and #value == 36 and
        value:match("^%x%x%x%x%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%x%x%x%x%x%x%x%x$") ~= nil
end

local function slug(value)
    return type(value) == "string" and value:match("^[a-z0-9][a-z0-9%-]*$") ~= nil
end

local function same(left, right)
    if type(left) ~= type(right) then return false end
    if type(left) ~= "table" then return left == right end
    if data.is_array(left) ~= data.is_array(right) then return false end
    for key, value in pairs(left) do
        if not same(value,right[key]) then return false end
    end
    for key in pairs(right) do
        if left[key] == nil then return false end
    end
    return true
end

local function digest_bytes(raw)
    assert(type(raw) == "string", "missing digest input bytes")
    if raw == "" then return "E3B0C44298FC1C149AFBF4C8996FB92427AE41E4649B934CA495991B7852B855" end
    return hash.sha256(bytes(raw)):upper()
end

local function read(file, expected)
    assert(os.isfile(file) and not os.islink(file), "Missing or linked resume original: " .. file)
    local raw = io.readfile(file,{encoding="binary"})
    local sha = digest_bytes(raw)
    assert(not expected or sha == expected, "Changed resume original: " .. file)
    local value = data.decode(raw,file)
    assert(data.is_object(value), "Invalid resume original object: " .. file)
    return value, sha
end

local function directory(root, run)
    assert(path.is_absolute(root) and uuid(run), "Invalid verification run identity")
    local dir = root
    for _, part in ipairs({".data","validation","verification",run}) do
        dir = path.join(dir,part)
        assert(os.isdir(dir) and not os.islink(dir), "Missing or linked verification ancestry: " .. dir)
    end
    return dir
end

local function source_rows(rows)
    assert(data.is_array(rows) and #rows > 0, "Missing resume source closure")
    local seen = {}
    for _, row in ipairs(rows) do
        assert(data.is_object(row) and type(row.path) == "string" and row.path ~= "" and
            digest(row.sha256) and not seen[row.path], "Invalid or duplicate resume source")
        seen[row.path] = true
    end
end

local function validate_shape(master, plans, expected)
    assert(master.schema == 1 and uuid(master.run) and routes[master.route] and master.offline == true and
        master.diagnostic == false and data.is_object(master.resumeIdentity) and
        data.is_object(master.resumeIdentity.effectiveInputs) and data.is_array(master.resumeIdentity.selectors) and
        #master.resumeIdentity.selectors == #plans and data.is_array(master.selections) and
        #master.selections == #plans, "Ineligible or unbound verification master")
    if expected then
        for _, key in ipairs({"route","host","target","host_arch","target_arch","offline","inputFileSha256","resumeIdentity"}) do
            assert(same(master[key],expected[key]), "Resume execution identity changed: " .. key)
        end
    end
    local selected = {}
    for i, plan in ipairs(plans) do
        local entry = master.selections[i]
        assert(slug(plan.name) and (plan.scope == "suite" or plan.scope == "case") and
            master.resumeIdentity.selectors[i] == (plan.selector or plan.name) and data.is_object(entry) and
            entry.run == master.run and entry.selection == i and entry.suite == plan.name and entry.scope == plan.scope and
            entry.selector == plan.selector and
            (entry.resumeCasesMode == "case" or entry.resumeCasesMode == "selection") and
            data.is_array(entry.requested) and #entry.requested == #plan.cases and
            data.is_array(entry.resumeCases) and #entry.resumeCases == #plan.cases,
            "Resume selection shape or order changed")
        assert(not expected or entry.resumeCasesMode == expected.selections[i].resumeCasesMode,
            "Resume coordinator capability changed")
        for j, case in ipairs(plan.cases) do
            local row = entry.resumeCases[j]
            local key = plan.name .. "/" .. case.id
            assert(slug(case.id) and not selected[key] and entry.requested[j] == case.id and
                data.is_object(row) and row.id == case.id and row.file == case.file,
                "Resume case shape or order changed")
            selected[key] = true
            source_rows(row.sources)
            assert(entry.resumeCasesMode ~= "selection" or same(row.sources,entry.sources),
                "Opaque selection supplied an unbound narrower closure")
        end
        source_rows(entry.sources)
    end
end

local function ids(values, allowed)
    if values == nil then return {} end
    assert(data.is_array(values), "Malformed resume case ID list")
    local set = {}
    for _, value in ipairs(values) do
        assert(allowed[value] and not set[value], "Unknown or repeated case in resume evidence")
        set[value] = true
    end
    return set
end

local function scoped_path(dir, relative)
    local parent, leaf = dir
    for part in relative:gmatch("[^/]+") do
        assert(part ~= "." and part ~= ".." and not part:find("[\\:]"), "Invalid receipt segment")
        if leaf then
            parent = path.join(parent,leaf)
            assert(os.isdir(parent) and not os.islink(parent), "Missing or linked receipt ancestry")
        end
        leaf = part
    end
    assert(leaf,"Missing receipt leaf")
    return path.join(parent,leaf)
end

local function native_failure_identity(request, terminal, case)
    local selected = data.is_array(request.cases) and #request.cases == 1 and request.cases[1]
    local assertion = terminal.case_assertion
    assert(data.is_object(selected) and selected.id == case.id and selected.file == case.file and
        data.is_object(assertion) and assertion.filter == selected.filter and
        type(assertion.harness) == "string" and path.is_absolute(assertion.harness) and
        digest(assertion.harness_sha256),"Missing settled native case-assertion identity")
    -- This projection only compares fields from two originals. It is never
    -- persisted or presented as a native case result.
    local identity = registry.copy(selected)
    identity.harness, identity.harness_sha256 = assertion.harness, assertion.harness_sha256
    return identity
end

local function native_receipt(root, dir, work, case, row, proof, status, pins)
    assert(data.is_object(proof.native), "Missing ordinary native process custody")
    local evidence = proof.native
    local function original(relative, key, binary)
        local file = scoped_path(dir,work .. relative)
        assert(digest(evidence[key]), "Missing native process pin: " .. key)
        if not binary then return read(file,evidence[key]) end
        assert(os.isfile(file) and not os.islink(file), "Missing native stream")
        local raw = io.readfile(file,{encoding="binary"})
        assert(digest_bytes(raw) == evidence[key],"Changed native stream: " .. file)
        return raw
    end
    local request = original("/rust-server/request.json","requestSha256")
    assert(request.profile == "server" and request.scope == "case" and request.result == "incomplete" and
        request.target == "x86_64-pc-windows-gnullvm" and digest(request.inputs) and
        digest(request.engine_sha256) and digest(request.harness_input_sha256) and
        data.is_array(request.cases) and #request.cases == 1,"Invalid native request scope")
    assert(row.diagnostic == false,"Diagnostic native evidence")
    local selected = request.cases[1]
    assert(data.is_object(selected) and selected.id == case.id and selected.file == case.file and
        type(selected.filter) == "string" and selected.filter:match("^[A-Za-z0-9_:]+$") and
        type(selected.source) == "string" and type(selected.declaration) == "string" and
        digest(selected.sha256) and digest(selected.declaration_sha256) and
        row.harness == evidence.harnessPath and row.harness_sha256 == evidence.harnessSha256 and
        type(row.harness) == "string" and path.is_absolute(row.harness) and digest(row.harness_sha256),
        "Native selected case or harness disagrees with its request")
    for key, value in pairs(selected) do
        assert(same(row[key],value),"Native declaration, filter or source changed")
    end
    local indexed = {}
    for _, entry in ipairs(pins) do indexed[entry.path] = entry.sha256 end
    assert(indexed[selected.source] == selected.sha256 and indexed[selected.declaration] == selected.declaration_sha256,
        "Native source was not in the original scope")
    local logs = "/native-logs/rust-server/"
    local command = original(logs .. "command.json","commandSha256")
    local started = original(logs .. "started.json","startedSha256")
    local exited = original(logs .. "exit.json","exitSha256")
    local compile = original(logs .. "stdout.log.harness-prebuild-exit.json","compileSha256")
    local helper = original(logs .. "private-files.json","helperReceiptSha256")
    original(logs .. "stdout.log.harness-prebuild","compileStdoutSha256",true)
    original(logs .. "stderr.log.harness-prebuild","compileStderrSha256",true)
    local stdout = original(logs .. "stdout.log","stdoutSha256",true)
    local stderr = original(logs .. "stderr.log","stderrSha256",true)
    assert(command.program == "cargo.exe" and digest(command.executable_sha256) and digest(command.argv_sha256) and
        started.started == true and exited.started == true and not exited.interrupted and exited.timed_out == false and
        type(started.start_time) == "number" and started.start_time == exited.start_time and
        type(exited.finished) == "number" and exited.finished >= exited.start_time and
        compile.exit == 0 and data.is_array(compile.command) and helper.target == request.target and digest(helper.sha256),
        "Native original work did not complete cleanly")
    local argv = {}
    assert(compile.command[#compile.command] == "--no-run","Native compilation is not build-only")
    for i=1,#compile.command-1 do
        assert(type(compile.command[i]) == "string","Invalid native compile argument")
        argv[i] = compile.command[i]
    end
    table.join2(argv,{"--","--exact","--test-threads=1",selected.filter})
    assert(hash.sha256(bytes(table.concat(argv,"\0"))):upper() == command.argv_sha256,
        "Native process argv disagrees with the compiled exact selector")
    local artifacts, matches = 0, 0
    local suffix = status == "pass" and " ... ok" or " ... FAILED"
    for line in stdout:gmatch("[^\r\n]+") do
        if line == "test " .. selected.filter .. suffix then matches = matches + 1 end
        if line:sub(1,1) == "{" and line:find("compiler-artifact",1,true) then
            local artifact = data.decode(line,"original Cargo artifact")
            if artifact.reason == "compiler-artifact" and type(artifact.executable) == "string" and
                path.absolute(artifact.executable,root) == path.absolute(row.harness,root) then
                artifacts = artifacts + 1
            end
        end
    end
    assert(matches == 1 and artifacts == 1, "Native output does not join the selected case and harness")
    if status == "pass" then
        assert(exited.exit_code == 0 and exited.status == 0 and
            stdout:find("test result: ok. 1 passed; 0 failed; 0 ignored",1,true),
            "Native original result did not pass its exact selector")
    else
        local announced = 0
        for line in stderr:gmatch("[^\r\n]+") do
            local image = line:match("^%s*Running .-%((.+)%)%s*$")
            if image and path.filename(image):match("^wreckshop%-[0-9a-f]+%.exe$") then
                assert(path.absolute(image,root) == path.absolute(row.harness,root),"Native assertion harness announcement crossed images")
                announced = announced + 1
            end
        end
        local text = stdout:gsub("\r\n","\n")
        local assertion = native_failure_identity(request,exited,case)
        local cleanup = original(logs .. "resume-cleanup.json","cleanupSha256")
        assert(row.failureKind == "case-assertion" and assertion.harness == row.harness and
            assertion.harness_sha256 == row.harness_sha256 and cleanup.verified == true and
            cleanup.drained == true and cleanup.caseId == case.id and
            cleanup.commandSha256 == evidence.commandSha256 and cleanup.exitSha256 == evidence.exitSha256 and
            exited.exit_code == 101 and exited.status == 101 and
            text:find("test result: FAILED. 0 passed; 1 failed; 0 ignored",1,true) and
            text:find("\n---- " .. selected.filter .. " stdout ----\n",1,true) and
            text:match("panicked at [^\n]+\nWRECKSHOP_CASE_ASSERTION: [^\n]+\n") and announced == 1,
            "Native failure is not an independently settled assertion failure")
    end
end

local function receipt(root, dir, run, plan, selection, case, proof, status, pins)
    local work = selection .. "-" .. plan.name
    local native = proof.kind == "native-rust-server"
    assert(data.is_object(proof) and proof.run == run and proof.selection == selection and
        proof.id == case.id and digest(proof.sha256),"Invalid resume case receipt custody")
    local relative
    if native then
        assert(plan.name == "native-rust-server" and plan.scope == "case",
            "Native resume proof is outside its registered single-case route")
        relative = work .. "/rust-server/" .. case.id .. "/result.json"
    else
        assert(proof.kind == nil or proof.kind == "runner", "Unknown verification case receipt type")
        relative = work .. "/" .. case.id .. "/verification.json"
    end
    assert(proof.path == relative, "Resume case receipt is outside its canonical path")
    local row = read(scoped_path(dir,relative),proof.sha256)
    assert(row.id == case.id and row.file == case.file and row.result == status and not row.diagnostic,
        "Resume case receipt disagrees with its original")
    if native then
        native_receipt(root,dir,work,case,row,proof,status,pins)
    else
        assert(row.run == run and row.suite == plan.name and row.scope == plan.scope,
            "Ordinary case receipt crossed runs")
        if status == "pass" then
            assert(registry.matches_case({name=plan.name,scope=plan.scope,cases={case}},1,row,run),
                "Nonpassing original case receipt")
        else
            assert(row.failureKind == "case-assertion","Failure receipt has no typed case assertion")
        end
    end
end

-- Capture only a provider-created original under a fresh, current run.
-- The caller publishes this reference atomically with its normal selection/master.
function native_case_proof(root, run, selection, plan, case, pins, status)
    assert(plan.name == "native-rust-server" and plan.scope == "case" and
        #plan.cases == 1 and case.id == plan.cases[1].id and
        type(selection) == "number" and selection >= 1 and selection % 1 == 0 and
        (status == "pass" or status == "fail"), "Invalid native resume capture")
    local dir = directory(root,run)
    local work = selection .. "-" .. plan.name
    local logs = work .. "/native-logs/rust-server/"
    local request_path = work .. "/rust-server/request.json"
    local relative = work .. "/rust-server/" .. case.id .. "/result.json"
    local row, sha = read(scoped_path(dir,relative))
    local descriptor_path = "tools/tests/suites/native-rust-server/" .. case.file
    local descriptor_pin
    for _, entry in ipairs(pins) do
        if entry.path == descriptor_path then descriptor_pin = entry.sha256 end
    end
    assert(digest(descriptor_pin) and case.file == "cases/" .. case.id .. ".json",
        "Native descriptor is outside the frozen registered selection")
    local descriptor = read(scoped_path(root,descriptor_path),descriptor_pin)
    assert(descriptor.id == case.id and descriptor.source == row.source and case.native_source == row.declaration and
        descriptor.filter == row.filter, "Native original disagrees with the frozen registered descriptor")
    assert(type(row.harness) == "string" and path.is_absolute(row.harness) and digest(row.harness_sha256) and
        os.isfile(row.harness) and not os.islink(row.harness) and
        hash.sha256(row.harness):upper() == row.harness_sha256, "Native harness changed before proof capture")
    local function pin(relative_file)
        local file = scoped_path(dir,relative_file)
        assert(os.isfile(file) and not os.islink(file), "Missing native proof original: " .. file)
        return hash.sha256(file):upper()
    end
    local native = {
        requestSha256=pin(request_path),
        commandSha256=pin(logs .. "command.json"),startedSha256=pin(logs .. "started.json"),
        exitSha256=pin(logs .. "exit.json"),stdoutSha256=pin(logs .. "stdout.log"),
        stderrSha256=pin(logs .. "stderr.log"),
        compileSha256=pin(logs .. "stdout.log.harness-prebuild-exit.json"),
        compileStdoutSha256=pin(logs .. "stdout.log.harness-prebuild"),
        compileStderrSha256=pin(logs .. "stderr.log.harness-prebuild"),
        helperReceiptSha256=pin(logs .. "private-files.json"),
        harnessPath=row.harness,harnessSha256=row.harness_sha256
    }
    if status == "fail" then native.cleanupSha256 = pin(logs .. "resume-cleanup.json") end
    local proof = {kind="native-rust-server",id=case.id,run=run,selection=selection,
        path=relative,sha256=sha,native=native}
    receipt(root,dir,run,plan,selection,case,proof,status,pins)
    return proof
end

local function dispatch_history(plan, result, count)
    assert(same(plan.dispatchOrder,result.dispatchOrder) and type(plan.startedUtc) == "string" and
        result.startedUtc == plan.startedUtc and result.finishedUtc >= plan.startedUtc,
        "Original verification dispatch identity changed")
    local order = plan.dispatchOrder
    assert(not order or data.is_array(order) and #order == count,"Invalid original dispatch order")
    assert(data.is_array(result.dispatched), "Missing actual verification dispatch order")
    local seen, last, started, pending = {}, plan.startedUtc, 0, false
    for i=1,count do
        local index = order and order[i] or i
        assert(type(index) == "number" and result.selections[index] and not seen[index],
            "Invalid logical index in original dispatch order")
        seen[index] = true
        local row = result.selections[index]
        if row.startedUtc then
            started = started + 1
            assert(not pending and result.dispatched[started] == index and row.disposition ~= "reused",
                "Original fresh dispatch is outside its ordered prefix")
            assert(type(row.finishedUtc) == "string" and row.startedUtc >= last and
                row.finishedUtc >= row.startedUtc and row.finishedUtc <= result.finishedUtc,
                "Original fresh dispatch order or clock disagrees")
            last = row.finishedUtc
        elseif row.disposition ~= "reused" then
            pending = true
        end
    end
    assert(started == #result.dispatched and
        (not result.resumeFailure or result.dispatched[started] == result.resumeFailure.selection),
        "Actual dispatch is not a prefix ending at its recorded failure")
end

local function historical(root, run, plans, expected, anchor, visiting)
    assert(uuid(run) and not visiting[run:lower()], "Invalid or cyclic verification resume chain")
    visiting[run:lower()] = true
    local dir = directory(root,run)
    local plan, plan_sha = read(path.join(dir,"plan.json"),anchor and anchor.planSha256)
    local result, result_sha = read(path.join(dir,"result.json"),anchor and anchor.resultSha256)
    validate_shape(plan,plans,expected)
    validate_shape(result,plans,plan)
    assert(plan.run == run and result.run == run and plan.result == "incomplete" and
        (result.result == "fail" or result.result == "pass") and type(result.finishedUtc) == "string" and
        same(plan.resumeOrigin,result.resumeOrigin), "Verification original is not a completed eligible attempt")
    dispatch_history(plan,result,#plans)

    local parent
    if result.resumeOrigin ~= nil then
        local previous = result.resumeOrigin
        assert(data.is_object(previous) and uuid(previous.run) and digest(previous.planSha256) and
            digest(previous.resultSha256), "Invalid verification resume parent anchor")
        parent = historical(root,previous.run,plans,expected,previous,visiting)
        assert(parent.result == "fail", "Resume parent is not a verified failure")
    end

    local failure = result.resumeFailure
    if result.result == "fail" then
        assert(data.is_object(failure) and failure.kind == "case-failed" and
            type(failure.selection) == "number" and plans[failure.selection] and slug(failure.caseId) and
            digest(failure.receiptSha256) and data.is_object(result.failure) and result.failure.phase == "dispatch" and
            result.failure.selection == failure.selection and (result.failure.case == failure.caseId or
                result.failure.case == nil and data.is_object(failure.proof) and failure.proof.kind == "native-rust-server"),
            "Original did not stop at an eligible case failure")
    else
        assert(failure == nil and result.failure == nil, "Passing verification has a contradictory failure")
    end

    local verified, unproven, failed = {}, {}, false
    for i, current_plan in ipairs(plans) do
        local entry, initial = result.selections[i], plan.selections[i]
        assert(initial.result == "unstarted" and same(initial.sources,entry.sources) and
            same(initial.resumeCases,entry.resumeCases), "Original selection sources changed between plan and result")
        assert(entry.result == "unstarted" or entry.result == "pass" or entry.result == "fail",
            "Original selection was cancelled, denied or not settled")
        assert(entry.result ~= "fail" or failure and failure.selection == i,
            "Unattributed verification failure")
        local allowed = {}
        for j, case in ipairs(current_plan.cases) do allowed[case.id] = j end
        local observed, reused = ids(entry.observed,allowed), ids(entry.reused,allowed)
        local completed = ids(entry.completed,allowed)
        local last_completed = 0
        for _, id in ipairs(entry.completed) do
            assert(allowed[id] > last_completed, "Original completion order disagrees with its plan")
            last_completed = allowed[id]
        end
        if entry.resumeCasesMode == "selection" then
            for position, id in ipairs(entry.observed) do
                assert(allowed[id] == position, "Opaque coordinator progress is outside the registered order")
            end
        end
        local proofs = entry.caseProofs or data.array()
        assert(data.is_array(proofs), "Malformed verification case proofs")
        local saved_path = path.join(dir,"selection-" .. i .. ".json")
        if entry.result == "unstarted" then
            assert(table.empty(observed) and table.empty(reused) and table.empty(completed) and #proofs == 0 and
                entry.startedUtc == nil and entry.finishedUtc == nil, "Unstarted verification includes proof")
            assert(not os.exists(saved_path) and not os.islink(saved_path), "Unstarted verification has an unexpected receipt")
        else
            local saved = read(saved_path)
            assert(same(saved,entry), "Selection receipt differs from the original master")
            if entry.disposition == "reused" then
                assert(entry.result == "pass" and table.empty(observed) and entry.startedUtc == nil and
                    entry.finishedUtc == nil and #proofs == #current_plan.cases, "Reuse claimed fresh execution")
            else
                assert(type(entry.startedUtc) == "string" and type(entry.finishedUtc) == "string" and
                    entry.startedUtc <= entry.finishedUtc, "Original selection has no settled interval")
            end
            if failure and failure.selection == i then
                local j = allowed[failure.caseId]
                local id = failure.caseId
                local case = j and current_plan.cases[j]
                local proof = failure.proof
                local native = data.is_object(proof) and proof.kind == "native-rust-server"
                assert(entry.result == "fail" and case and not observed[id] and not reused[id] and not completed[id] and
                    (native and (entry.assertionFailure == nil or same(entry.assertionFailure,failure)) or
                    not native and same(entry.assertionFailure,failure)), "Original failed case disagrees with its selection")
                if native then
                    assert(proof.sha256 == failure.receiptSha256, "Native failure proof digest disagrees")
                else
                    proof = {run=run,selection=i,id=id,path=i .. "-" .. current_plan.name .. "/" .. id .. "/verification.json",
                        sha256=failure.receiptSha256}
                end
                receipt(root,dir,run,current_plan,i,case,proof,"fail",entry.resumeCases[j].sources)
                failed = true
            end
        end
        local checked, last_case = {}, 0
        for _, proof in ipairs(proofs) do
            assert(data.is_object(proof), "Malformed original case proof")
            local id, j = proof.id, allowed[proof.id]
            assert(j and j > last_case and not checked[id] and (not failure or failure.selection ~= i or failure.caseId ~= id),
                "Invalid or duplicate verification case proof")
            last_case = j
            local scoped = entry.resumeCases[j].sources
            if reused[id] then
                local prior = parent and parent.verified[i][id]
                assert(not observed[id] and prior and same(prior.proof,proof) and same(prior.sources,scoped),
                    "Invalid previous reuse link")
            else
                assert(entry.result == "pass" and completed[id] or observed[id],
                    "Fresh case receipt has no original progress or completion")
                receipt(root,dir,run,current_plan,i,current_plan.cases[j],proof,"pass",scoped)
            end
            checked[id] = {proof=proof,sources=scoped}
        end
        for id in pairs(reused) do assert(checked[id], "Reuse does not have an immutable original") end
        if result.result == "pass" then assert(entry.result == "pass","Passing original has an incomplete selection") end
        verified[i], unproven[i] = checked, {}
        for j, case in ipairs(current_plan.cases) do
            local id = case.id
            local was_failed = failure and failure.selection == i and failure.caseId == id
            if entry.result == "pass" then assert(completed[id],"Passing selection is missing a requested case") end
            if not checked[id] and not was_failed then
                local prior = parent and parent.verified[i][id]
                if prior and not observed[id] and not completed[id] and same(prior.sources,entry.resumeCases[j].sources) then
                    -- A second failed attempt can stop before it reaches an earlier credited selection.
                    checked[id] = prior
                elseif observed[id] or completed[id] or prior or parent and parent.unproven[i][id] then
                    unproven[i][id] = true
                end
            end
        end
    end
    assert(result.result == "pass" or failed, "Original case failure is unbound")
    visiting[run:lower()] = nil
    return {verified=verified,unproven=unproven,result=result.result,failure=failure,
        origin={run=run,planSha256=plan_sha,resultSha256=result_sha}}
end

function prepare(options, plans, record)
    local run = options.resume_from
    assert(uuid(run) and uuid(record.run) and run:lower() ~= record.run:lower(), "Invalid resume-from UUID")
    assert(not options.diagnostic and not options.slot and not options.slot_fixture and not options.data_root,
        "Resume requires an ordinary primary verification")
    validate_shape(record,plans)
    local identity = record.resumeIdentity.effectiveInputs
    assert(same(identity.suites,options.inputs) and identity.inputFileSha256 == options.input_digest and
        identity.compactRolePublicationSha256 == options.compact_role_publication_sha256 and
        identity.label == options.label and identity.keep == options.keep, "Current effective verification inputs differ")
    local original = historical(options.root,run,plans,record,nil,{})
    assert(original.result == "fail", "Resume requires a verified failed run")
    local failed_selection = original.failure.selection
    local reuse, order, retry, pending = data.array(), data.array({failed_selection}), {}, data.array()
    for i, plan in ipairs(plans) do
        local current = record.selections[i]
        local reused, affected, count = {}, data.array(), 0
        local failed_case = i == failed_selection and original.failure.caseId or nil
        if failed_case then table.insert(affected,failed_case) end
        for j, case in ipairs(plan.cases) do
            if case.id ~= failed_case then
                local before = original.verified[i][case.id]
                if before and same(before.sources,current.resumeCases[j].sources) then
                    reused[case.id], count = before.proof, count+1
                elseif before or original.unproven[i][case.id] then
                    table.insert(affected,case.id)
                end
            end
        end
        assert(current.resumeCasesMode == "case" or count == 0 or count == #plan.cases,
            "Coordinator cannot partially resume protected cases")
        reuse[i] = reused
        if #affected > 0 and current.resumeCasesMode == "case" then retry[i] = affected end
        if i ~= failed_selection then table.insert(#affected > 0 and order or pending,i) end
    end
    table.join2(order,pending)
    return {origin=original.origin,reuse=reuse,order=order,retry=retry}
end

function confirm(options, plans, record, decision)
    assert(same(prepare(options,plans,record),decision), "Verification resume custody changed")
    return true
end
