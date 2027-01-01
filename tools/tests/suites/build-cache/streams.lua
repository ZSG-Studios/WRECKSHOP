-- The worker build and the worker check keep both output streams. A lost stream is reported beside the first error.
local names = {log="buildLogSha256",diagnostics="buildStderrSha256"}

local function module(ctx,name)
    return import("tools.pipeline.domains." .. name,{rootdir=ctx.root,anonymous=true})
end

-- Real files and the real hash function. A folder in place of a file stands for an unreadable stream.
local function capture(ctx,dir,streams,action,fields)
    local files = module(ctx,"build.files")
    local log,diagnostics = path.join(dir,"stdout.log"),path.join(dir,"stderr.log")
    for file,text in pairs({[log]=streams.log,[diagnostics]=streams.diagnostics}) do
        if text == "folder" then os.mkdir(file)
        elseif text ~= "missing" then io.writefile(file,text,{encoding="binary"}) end
    end
    local entry,out,err,refusal = {}
    try {
        function() out,err = module(ctx,"build.guests").worker_capture(entry,files,log,diagnostics,action,fields) end,
        catch {function(reason) refusal = tostring(reason) end}
    }
    return entry,refusal,out,err,files
end

local function refused(text,refusal)
    assert(refusal and refusal:find(text,1,true),"expected " .. text .. ", observed " .. tostring(refusal))
end

local cases = {}

cases["worker-streams-lost-after-failure"] = function(ctx,dir)
    local entry,refusal = capture(ctx,dir,{log="missing",diagnostics="folder"},function() raise("first error 101") end)
    refused("first error 101",refusal)
    assert(not refusal:find("evidence",1,true),"the lost streams replaced the first error")
    local lost = assert(entry.evidence_errors,"lost streams were not reported")
    assert(lost.testLogSha256:find("stdout.log",1,true) and lost.workerStderrSha256:find("stderr.log",1,true),
           "a report does not name its stream")
    assert(entry.testLogSha256 == nil and entry.workerStderrSha256 == nil,"a lost stream has a hash")
end

cases["worker-stream-missing-after-success"] = function(ctx,dir)
    for _,row in ipairs({{"log","testLogSha256","workerStderrSha256"},{"diagnostics","workerStderrSha256","testLogSha256"}}) do
        local folder = path.join(dir,row[1])
        os.mkdir(folder)
        local streams = {log="output",diagnostics="output"}
        streams[row[1]] = "missing"
        local entry,refusal = capture(ctx,folder,streams,function() return "output","output" end)
        refused("worker stream evidence unavailable",refusal)
        assert(entry.evidence_errors[row[2]] and entry.evidence_errors[row[3]] == nil and
               entry[row[2]] == nil and entry[row[3]],"the wrong stream was reported for " .. row[1])
    end
end

cases["worker-stream-bytes-differ"] = function(ctx,dir)
    for _,row in ipairs({{"log","other","errors"},{"diagnostics","output","other"}}) do
        local folder = path.join(dir,row[1])
        os.mkdir(folder)
        local entry,refusal = capture(ctx,folder,{log="output",diagnostics="errors"},function() return row[2],row[3] end)
        refused("worker stream evidence differs",refusal)
        assert(entry.evidence_errors == nil,"readable streams were reported as lost")
    end
end

cases["worker-streams-recorded"] = function(ctx,dir)
    local entry,refusal,out,err,files = capture(ctx,dir,{log="output\r\n",diagnostics=""},function() return "output\r\n","" end)
    assert(refusal == nil,"complete streams were refused: " .. tostring(refusal))
    assert(out == "output\r\n" and err == "" and entry.evidence_errors == nil and
           entry.testLogSha256 == files.digest(out) and entry.workerStderrSha256 == files.digest(err),
           "stream hashes were not recorded")
end

cases["worker-build-stream-names"] = function(ctx,dir)
    local entry,refusal,_,_,files = capture(ctx,dir,{log="output",diagnostics="errors"},function() return "output","errors" end,names)
    assert(refusal == nil,"complete build streams were refused: " .. tostring(refusal))
    assert(entry.buildLogSha256 == files.digest("output") and entry.buildStderrSha256 == files.digest("errors") and
           entry.testLogSha256 == nil and entry.workerStderrSha256 == nil,"build streams used the names of the worker check")
end

-- The real guests.run on a small checkout. Only the receipt store, the toolchain and the compiler are stand-ins.
-- The stand-in for proof.execute keeps the rules of the real one for exitCode, result and error.
local standins = {
    ["build/proof.lua"] = [[
function claim(ctx,e) return {data=e.data,run="fixture"} end
function execute(ctx,e,claim,subject,action)
    local entry = {subject=subject,build={},exitCode=1,result="fail"}
    local work,logs = path.join(claim.data,"testing",subject,claim.run),path.join(claim.data,"logs",subject,claim.run)
    os.mkdir(work)
    os.mkdir(logs)
    try {
        function()
            action(entry,work,logs)
            if entry.result ~= "blocked" then entry.exitCode,entry.result = 0,"pass" end
        end,
        catch {function(reason)
            entry.error,entry.result = tostring(reason),"fail"
            if entry.exitCode == 0 then entry.exitCode = 1 end
        end}
    }
    e.receipts[subject] = entry
    return entry
end
function close(ctx,claim,result) return result end
]],
    ["build/cargo.lua"] = "function invoke(ctx,e,argv,opt) return e.compile(opt) end\n",
    ["build/workspace.lua"] = "function versions() end\n",
    ["build/guest_tools.lua"] = "function unused() end\n",
    ["build/freshness.lua"] = "function unused() end\n",
    ["backlog/common.lua"] = "function unused() end\n"
}

local function matrix(ctx,dir,compile)
    local root = path.join(dir,"root")
    for _,name in ipairs({"addons","experiences","tools/tests/expected.json","tools/pipeline/core/data.lua",
                          "tools/pipeline/domains/build/catalog.json",
                          "tools/pipeline/domains/verification/discovery/inventory.lua"}) do
        os.mkdir(path.directory(path.join(root,name)))
        os.cp(path.join(ctx.root,name),path.join(root,name))
    end
    for name,text in pairs(standins) do
        local file = path.join(root,"tools/pipeline/domains",name)
        os.mkdir(path.directory(file))
        io.writefile(file,text)
    end
    local data = import("tools.pipeline.core.data",{rootdir=ctx.root,anonymous=true})
    local language = data.read(path.join(root,"tools/pipeline/domains/build/catalog.json")).Targets[1].Id
    local files = table.copy(module(ctx,"build.files"))
    files.snapshot = function() return {} end
    files.exclusive = function(_,action) return action() end
    local e = {root=root,data=path.join(dir,"data"),output=path.join(dir,"output"),exe_suffix=".exe",
               files=files,receipts={},compile=compile}
    local worker = path.join(e.output,"debug","wreckshop-worker.exe")
    os.mkdir(path.directory(worker))
    io.writefile(worker,"fixture")
    module(ctx,"build.guests").run({root=root,command="check",inputs={language=language},cancelled=function() return false end},e)
    local producer = "game/runtime/addon-worker/build"
    local built,all,guest,subject = e.receipts[producer],e.receipts["workspace/addons"]
    for name,entry in pairs(e.receipts) do
        if name ~= producer and name ~= "workspace/addons" then
            assert(not guest,"more than one guest was selected")
            guest,subject = entry,name
        end
    end
    assert(built and all and guest,"the matrix did not reach the worker build and one guest")
    local receipts = path.join(e.data,"validation")
    assert(guest.result == "blocked" and all.counts.blocked == 1 and all.counts.executed == 0,
           "a guest ran without a worker")
    assert(path.normalize(path.absolute(guest.blockedBy,path.join(receipts,subject,"fixture"))) ==
           path.normalize(path.absolute(path.join(receipts,producer,"fixture","result.json"))),
           "blockedBy does not lead from the guest receipt to the worker receipt")
    assert(built.result == "fail" and built.stage == "build-worker" and built.build.artifacts == nil,
           "the worker build was accepted")
    return built
end

cases["worker-build-streams-lost"] = function(ctx,dir)
    local built = matrix(ctx,dir,function(opt)
        os.mkdir(opt.stderr)
        opt.exited(101)
        raise("compiler failed with status 101")
    end)
    assert(built.exitCode == 101 and built.error:find("compiler failed with status 101",1,true),
           "the compiler exit was replaced: " .. tostring(built.error))
    local lost = assert(built.evidence_errors,"lost build streams were not reported")
    assert(lost.buildLogSha256 and lost.buildStderrSha256 and built.testLogSha256 == nil and
           built.workerStderrSha256 == nil,"wrong report of the lost build streams")
end

cases["worker-build-stream-missing-after-success"] = function(ctx,dir)
    local built = matrix(ctx,dir,function(opt)
        io.writefile(opt.stdout,"output",{encoding="binary"})
        opt.exited(0)
        return "output",""
    end)
    assert(built.exitCode == 1 and built.error:find("worker stream evidence unavailable",1,true) and
           built.evidence_errors.buildStderrSha256 and built.buildLogSha256,
           "a build without its stderr was accepted")
end

function check(ctx,id,dir)
    assert(cases[id],"unknown stream case " .. id)(ctx,dir)
end
