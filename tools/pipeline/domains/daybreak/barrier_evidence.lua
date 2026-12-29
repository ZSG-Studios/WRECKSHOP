-- Pure projection of already retained public observations. No reads, clocks,
-- hashes, waits or process actions. The provider owns original custody, input
-- approval, authority, occurrence and child-allocation verification BEFORE use.
local function natural(v)
    return type(v)=="number" and v>=0 and v<=9007199254740991 and v%1==0
end
local function text(v) return type(v)=="string" and #v>0 end
local function digest(v)
    return type(v)=="string" and #v==64 and v:match("^[0-9A-F]+$")~=nil
end

-- request: name,role,attempt,pid,capture,run,session,identity,now,deadline,
--          signals (original plan.Signals), source (original source path),
--          afterLine (exclusive fence maintained separately for each source).
-- record: original observations.lua role record. signal: original plan signal.
-- retained: provider-retained original observation binding, NOT a PNG hash:
--   observation (same object), originalRef, sha256, name,role,attempt,pid,
--   capture,run,session,identity.
-- For client signals retained.rows is the original ordered client_rows array;
-- it must include the selected object and all preceding original rows.
-- Only HostReady, FirstBaseline and exact ConfirmedTick signals are projected.
-- Other barriers need their own reviewed original evidence path; refuse them.
function project(request,record,signal,observation,retained)
    assert(type(request)=="table" and type(record)=="table" and
        type(signal)=="table" and type(observation)=="table" and type(retained)=="table",
        "Missing original barrier inputs")
    assert(text(request.name) and text(request.role) and natural(request.attempt) and request.attempt>0 and
        natural(request.pid) and request.pid>0 and type(request.capture)=="string" and
        #request.capture==32 and request.capture:match("^%x+$"),"Invalid actual barrier child")
    assert(natural(request.now) and natural(request.deadline) and request.now<request.deadline and
        natural(request.afterLine),"Missing original deadline or chronology fence")
    assert(type(request.signals)=="table" and request.signals[request.name]==signal,
        "Barrier signal is not the original named plan entry")
    assert(natural(request.run) and request.run>0 and natural(request.session) and request.session>0 and
        natural(request.identity) and request.identity>0 and
        record.run==request.run and record.session==request.session and record.identity==request.identity and
        record.role==request.role and record.attempt==request.attempt and record.pid==request.pid and
        record.native_capture==request.capture and signal.SourceRole==request.role and
        (signal.Attempt==nil or signal.Attempt==request.attempt),"Crossed original barrier source")
    -- These names require independent frame, retirement, control or protocol
    -- facts; a public baseline/commit cannot stand in for those observations.
    local specialised={ ["replacement-attempt"]=true,["blank-menu-camera"]=true,
        ["protocol-refusal"]=true,["fresh-worker-control"]=true,
        ["replacement-retired-old-peer-before-timeout"]=true,
        ["overlap-retired-old-generation"]=true,["single-generation-effect"]=true,
        ["b-clean-away"]=true,["b-crash-away"]=true }
    assert(not specialised[request.name],"Barrier requires independent specialised evidence")
    for _,key in ipairs({"name","role","attempt","pid","capture","run","session","identity"}) do
        assert(retained[key]==request[key],"Retained barrier identity differs: "..key)
    end
    assert(retained.observation==observation and text(observation.originalRef) and text(observation.originalRaw) and
        retained.originalRef==observation.originalRef and digest(retained.sha256),
        "Missing retained original barrier observation")
    local line=observation.line
    if signal.Kind=="HostReady" then
        assert(request.role=="Host" and record.online==observation,"Missing original Host online observation")
    elseif signal.Kind=="FirstBaseline" or signal.Kind=="ConfirmedTick" then
        assert(natural(observation.tick),"Missing original barrier tick")
        if request.role=="Host" then
            local header=record.authority_header
            assert(type(header)=="table" and header.kind=="authorityCapture" and header.schemaVersion==1 and
                header.runId==request.run and header.sessionId==request.session and header.process==request.identity and
                observation.kind=="laneCommit" and observation.snapshotStatus=="observed" and
                observation.snapshot,"Missing original Host commit")
            -- Authority sequence 1 follows header line 1.
            assert(natural(observation.sequence) and observation.sequence>0,"Missing authority sequence")
            line=observation.sequence+1
            assert(signal.Kind=="ConfirmedTick","Host baseline is not a client first baseline")
        else
            local header=record.capture_header
            assert(type(header)=="table" and header.kind=="capture" and header.schemaVersion==1 and
                header.role=="client" and header.runId==request.run and header.sessionId==request.session and
                header.process==request.identity and observation.process==request.identity,
                "Missing original client capture binding")
            assert(type(observation.epoch)=="string" and observation.epoch:match("^[1-9]%d*$") and
                (#observation.epoch<19 or (#observation.epoch==19 and observation.epoch<="9223372036854775807")),
                "Missing lossless original baseline epoch")
            assert(type(retained.rows)=="table","Missing ordered original client observations")
            local found,previous=false,0
            local limit=signal.Kind=="FirstBaseline" and signal.ByTick or signal.Tick
            assert(natural(limit),"Missing original signal cutoff")
            for _,row in ipairs(retained.rows) do
                assert(type(row)=="table" and row.process==request.identity and natural(row.line) and
                    row.line>previous and natural(row.tick),"Original client chronology differs")
                previous=row.line
                assert(row.tick<=limit,"Original client passed registered cutoff")
                if row==observation then found=true;break end
                assert(not (signal.Kind=="FirstBaseline" and row.baseline==true) and
                    not (signal.Kind=="ConfirmedTick" and row.tick==signal.Tick),
                    "Skipped original first matching observation")
            end
            assert(found,"Selected client observation absent from original ordered rows")
        end
        if signal.Kind=="FirstBaseline" then
            assert(observation.baseline==true and natural(signal.ByTick) and observation.tick<=signal.ByTick,
                "Missing original baseline before cutoff")
        else
            assert(natural(signal.Tick) and observation.tick==signal.Tick,"Original barrier tick differs")
            if request.role~="Host" then
                assert(record.baselineEpoch==observation.epoch,"Original baseline epoch changed")
            end
        end
    else
        assert(false,"Unsupported public barrier signal; independent original evidence required")
    end
    assert(natural(line) and line>request.afterLine,"Original barrier chronology differs")
    local source=request.role=="Host" and signal.Kind=="ConfirmedTick" and record.authority or record.stdout
    assert(text(source) and request.source==source and retained.source==source and
        observation.originalRef==source..":"..string.format("%.0f",line),
        "Original barrier source reference differs")
    return {name=request.name,role=request.role,attempt=request.attempt,pid=request.pid,
        capture=request.capture,sha256=retained.sha256}
end
