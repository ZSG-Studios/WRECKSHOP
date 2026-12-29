-- Public Full timing and receipt projection. Only the provider issues
-- controls. Its observation before the call supplies the lower tick bound.
local opts = {rootdir=path.join(os.scriptdir(),"../gameplay/session"),anonymous=true}
local src = import("sources",opts)
local identity = import("identity",opts)
local json = import("core.base.json",{anonymous=true})

function observe(record,step,name,tick,cutoff)
    local rows = record.controlTiming
    local row = {step=step,name=name,notBeforeTick=tick,beforeTick=cutoff,enteredMs=os.mclock(),phase="call-entered"}
    rows[#rows+1] = row
    -- In a failed run the last completed boundary is retained, never an
    -- estimated return time or an exception string from the provider.
    return function(observed_tick)
        row.returnedMs,row.phase = os.mclock(),"call-returned"
        -- The last sampled Host tick can still trail the applied receipt.
        -- Retain it as an observation only, never as a control bound.
        row.returnObservedTick = observed_tick
    end
end

local function unchanged(original,proof)
    for _,key in ipairs({"Control","Tick","EvidenceId","Status","EffectiveMask","WorkerIncarnation",
                         "ServerPid","RunId","SessionId","ProcessIdentity","Reason","Scope"}) do
        assert(original[key] ~= nil and original[key] == proof[key],"Full original receipt differs at " .. key)
    end
end

function publish(root,record,joined,host,plan,data)
    local rows = data.array()
    local calls = assert(record.controlTiming,"Missing original Full call observations")
    for i,step in ipairs(plan.Steps) do
        if step.Action == "Control" then
            local ordinal = #rows+1
            local proof = assert(joined.controls[ordinal],"Missing original Full control receipt")
            local call = assert(calls[ordinal],"Missing original Full invocation")
            assert(type(proof.sourcePath) == "string","Missing original Full receipt path")
            local directory = path.filename(path.directory(proof.sourcePath))
            local suffix = directory:match("^connection%-evidence%-([a-f0-9]+)$")
            assert(directory == "connection-evidence" or (suffix and #suffix == 32),
                "Unknown original Full receipt directory")
            local leaf = directory.."/control-"..identity.decimal(ordinal)..".json"
            local file = path.join(root,leaf)
            assert(proof.sourcePath == file and proof.originalRef == file..":1" and src.pin(proof.sha256),
                "Full receipt pointer differs from the original")
            local raw,sha = src.read(file,proof.sha256,false,65536)
            assert(raw == proof.originalRaw,"Original Full control bytes differ")
            local original = data.decode(raw,leaf)
            unchanged(original,proof)
            assert(step.Role == "Host" and step.Control == proof.Control and call.name == step.Control and
                call.step == i and call.phase == "call-returned" and call.returnedMs >= call.enteredMs and
                src.positive(call.notBeforeTick) and call.notBeforeTick <= proof.Tick and
                step.BeforeTick == call.beforeTick and proof.beforeTick == step.BeforeTick and
                proof.Tick < step.BeforeTick and proof.Status == "applied" and proof.Reason == json.purenull and
                proof.RunId == joined.sessionId and proof.SessionId == joined.sessionId and
                proof.ProcessIdentity == host.identity and proof.ServerPid == host.pid and
                proof.EvidenceId == "host-control-"..identity.decimal(host.pid).."-"..ordinal.."-"..identity.decimal(proof.Tick),
                "Original Full control differs from the launched Host, invocation or window")
            rows[ordinal] = {name=proof.Control,tick=proof.Tick,role=host.role,attempt=host.attempt,
                process=host.identity,serverPid=host.pid,scope=proof.Scope,workerIncarnation=proof.WorkerIncarnation,
                requestOrdinal=ordinal,notBeforeTick=call.notBeforeTick,beforeTick=step.BeforeTick,
                receiptPath=leaf,receiptSha256=sha,evidenceId=leaf.."@"..sha,nativeEvidenceId=proof.EvidenceId}
        end
    end
    assert(#rows > 0 and #rows == #calls and #rows == #joined.controls,"Unbound original Full control records")
    return rows
end
