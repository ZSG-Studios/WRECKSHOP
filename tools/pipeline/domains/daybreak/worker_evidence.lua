-- Original Windows worker lifetimes, decoded only after original Host closure.
-- This reader never observes a process or reconstructs a missing occurrence.
local json=import("core.base.json",{anonymous=true})
local src=import("sources",{rootdir=path.join(os.scriptdir(),"../gameplay/session"),anonymous=true})
local source_clock="Windows FILETIME; 100ns since 1601-01-01 UTC"

local function integer(v,minimum,maximum)
    return type(v)=="number" and v%1==0 and v>=minimum and v<=maximum
end
local function decimal(v)
    assert(integer(v,0,9007199254740991),"worker lifetime counter is not lossless")
    return string.format("%.0f",v)
end
local function ticks(v)
    return type(v)=="string" and v:match("^[1-9]%d*$") and
        (#v<20 or #v==20 and v<="18446744073709551615")
end
local function earlier(a,b) return #a<#b or #a==#b and a<b end
local function shape(data,row,names)
    assert(data.is_object(row),"worker lifetime row is not an object")
    local fields={};for key in names:gmatch("%S+") do fields[key]=true;assert(row[key]~=nil,"missing native worker lifetime field") end
    for key in pairs(row) do assert(fields[key],"unexpected native worker lifetime field") end
end
local function authority(host,obs,row,kind)
    assert(type(row)=="table" and row.kind==kind and integer(row.sequence,1,9007199254740991) and
        obs.journal[row.sequence]==row and row.originalRef==host.authority..":"..decimal(row.sequence+1) and
        type(row.originalRaw)=="string","worker lifecycle is not its retained original Host occurrence")
end
local function one(host,obs,kind,pid,inc)
    local found
    for _,row in pairs(obs.journal) do
        if row.kind==kind and obs.decimal(row.incarnation)==inc and row.workerPid~=json.purenull and
            row.workerPid~=nil and obs.decimal(row.workerPid)==pid then
            authority(host,obs,row,kind);assert(not found,"ambiguous original worker lifecycle occurrence");found=row
        end
    end
    return found
end

-- base MUST be the exact original Host request's WRECKSHOP_WORKER_LOG value.
-- The caller retains that value on host.workerLog before launch. Its fresh run
-- directory and actual native Host acquisition/closure are checked below.
-- report.workerEvidence feeds check_lifetimes unchanged. Explicitly qualified
-- nonzero Full rows remain separate; no normal clean verdict is made for them.
function read(host,obs,starts,stops,base)
    assert(type(host)=="table" and host.role=="Host" and type(obs)=="table" and
        type(starts)=="table" and type(stops)=="table" and host.workerLog==base and
        type(base)=="string" and path.is_absolute(base) and path.filename(base)=="worker.log" and
        path.filename(host.directory)=="Host" and base==path.join(path.directory(host.directory),"worker.log"),
        "original Host-configured worker lifetime base unavailable")
    assert(integer(host.pid,1,4294967295) and type(host.native_capture)=="string" and
        #host.native_capture==32 and host.native_capture:match("^%x+$"),"original Host acquisition unavailable")
    local data=assert(obs.data)
    local files={}
    local function document(file)
        local raw,sha=src.read(file,nil,false,4096);files[file]=sha
        return data.decode(raw,file)
    end
    local running=document(path.join(host.directory,"running.json"))
    local terminal=document(path.join(host.directory,"terminal.json"))
    assert(running.schema==1 and running.pid==host.pid and running.capture==host.native_capture and
        terminal.schema==1 and terminal.pid==host.pid and terminal.cleanup_failed==false and
        terminal.held==false and terminal.accounting_complete==true and data.is_array(terminal.remaining) and
        #terminal.remaining==0 and terminal.capture_status and terminal.capture_status.final==true and
        terminal.capture_status.pid==host.pid and terminal.capture_status.capture==host.native_capture,
        "original Host lifetime source writers are not closed")
    local header,footer=host.authority_header,host.authority_end
    assert(header and header.kind=="authorityCapture" and header.schemaVersion==1 and header.runId==host.run and
        header.sessionId==host.session and header.process==host.identity and header.originalRef==host.authority..":1" and
        footer and footer.complete==true and footer.stopComplete==true and footer.droppedRecords==0 and
        footer.incompleteTicks==0,"worker lifetime scope lacks original closed Host authority")
    local report={host=nil,workerEvidence=nil,qualifiedFullRows={},allProcesses={},sources={},files=files,unobservedAttempts={}}
    local normal,normal_starts,normal_stops={}, {},{}
    local seen,used_sequences,births={},{},{}
    local parent_birth,source_id
    local paths=os.files(base..".lifetime-*.jsonl")
    table.sort(paths) -- Publication order only; joins always use actual identity.
    for _,file in ipairs(paths) do
        local leaf=path.filename(file)
        local inc=leaf:match("^worker%.log%.lifetime%-([1-9]%d*)%.jsonl$")
        assert(inc,"unexpected native worker lifetime filename")
        local raw,sha=src.read(file,nil,false,4096);files[file]=sha
        local first,last=raw:match("^([^\r\n]+)\n([^\r\n]+)\n$")
        assert(first and last,"native worker lifetime requires two complete original rows")
        local a,b=data.decode(first,file.."#1"),data.decode(last,file.."#2")
        shape(data,a,"schema sourceId parentPid parentBirthId pid birthId incarnation event startSequence startedRef")
        shape(data,b,"schema sourceId parentPid parentBirthId pid birthId incarnation event exitSequence exitedRef exited exitCode")
        assert(a.schema==1 and b.schema==1 and a.event=="started" and b.event=="exited" and
            integer(a.pid,1,4294967295) and a.pid~=host.pid and a.parentPid==host.pid and
            integer(a.incarnation,1,9007199254740991) and decimal(a.incarnation)==inc and
            ticks(a.parentBirthId) and ticks(a.birthId) and not earlier(a.birthId,a.parentBirthId) and
            ticks(b.exited) and earlier(a.birthId,b.exited) and integer(b.exitCode,-2147483648,2147483647) and
            a.sourceId=="windows-host-"..decimal(host.pid).."-"..a.parentBirthId and
            a.startedRef==leaf.."#1" and b.exitedRef==leaf.."#2" and
            integer(a.startSequence,1,9007199254740991) and integer(b.exitSequence,1,9007199254740991) and
            a.startSequence<b.exitSequence,"native worker lifetime identity, clock or occurrence differs")
        for _,key in ipairs({"sourceId","parentPid","parentBirthId","pid","birthId","incarnation"}) do
            assert(a[key]==b[key],"native worker birth and exit belong to different originals")
        end
        assert(not parent_birth or parent_birth==a.parentBirthId,"worker lifetimes belong to different original Host births")
        assert(not source_id or source_id==a.sourceId,"worker lifetimes crossed original collector streams")
        parent_birth,source_id=a.parentBirthId,a.sourceId
        local pid=decimal(a.pid);local key=pid.."/"..inc;local birth=pid.."/"..a.birthId
        assert(not seen[key] and not births[birth] and not used_sequences[a.startSequence] and not used_sequences[b.exitSequence],
            "original worker lifetime, birth or occurrence reused")
        seen[key]=true;births[birth]=true;used_sequences[a.startSequence]=true;used_sequences[b.exitSequence]=true
        local start,stop=starts[key],stops[key]
        if start then authority(host,obs,start,"workerReady");assert(start.workerPid==a.pid and start.incarnation==a.incarnation,"original Ready differs from worker lifetime") end
        if stop then authority(host,obs,stop,"workerShutdown");assert(stop.workerPid==a.pid and stop.incarnation==a.incarnation,"original shutdown differs from worker lifetime") end
        local row={pid=a.pid,birthId=a.birthId,parentPid=a.parentPid,parentBirthId=a.parentBirthId,
            incarnation=a.incarnation,startedRef=a.startedRef,exitedRef=b.exitedRef,exitCode=b.exitCode,
            sourceId=a.sourceId,startSequence=a.startSequence,exitSequence=b.exitSequence,exited=b.exited,
            source=file,sha256=sha,startOriginalRef=file.."#1",exitOriginalRef=file.."#2",
            originalStartRaw=first,originalExitRaw=last,clock=source_clock,sourceClock=source_clock}
        table.insert(report.allProcesses,row)
        table.insert(report.sources,{path=file,sha256=sha,sourceId=a.sourceId,incarnation=a.incarnation,pid=a.pid,
            startedRef=a.startedRef,exitedRef=b.exitedRef,startOriginalRef=row.startOriginalRef,exitOriginalRef=row.exitOriginalRef,sourceClock=source_clock})
        local q=one(host,obs,"workerQualification",pid,inc)
        local lost=one(host,obs,"workerLost",pid,inc)
        if b.exitCode~=0 and start and q and lost and q.outcome=="exited" and q.exitCode==b.exitCode and
            q.refusal==json.purenull and q.failure==json.purenull and q.osErrorKind==json.purenull and
            type(lost.failure)=="table" and lost.failure.kind=="exited" and
            (lost.failure.exitCode==nil or lost.failure.exitCode==json.purenull or lost.failure.exitCode==b.exitCode) and
            obs.decimal(q.requestedIncarnation)==inc and q.sequence>start.sequence and lost.sequence>q.sequence and
            (not stop or stop.sequence>lost.sequence) then
            row.readyRef=start.originalRef;row.qualificationRef=q.originalRef;row.lostRef=lost.originalRef
            row.shutdownRef=stop and stop.originalRef or json.purenull
            table.insert(report.qualifiedFullRows,row)
        else
            -- Unexpected nonzero, pre-Ready and otherwise unmatched rows stay
            -- in the strict clean join; they cannot silently disappear as gaps.
            table.insert(normal,row)
            if start then normal_starts[key]=start end
            if stop then normal_stops[key]=stop end
        end
    end
    for key,start in pairs(starts) do
        authority(host,obs,start,"workerReady")
        assert(key==decimal(start.workerPid).."/"..decimal(start.incarnation) and seen[key],"original worker Ready lacks its actual native lifetime file")
    end
    for key,stop in pairs(stops) do
        authority(host,obs,stop,"workerShutdown")
        assert(key==decimal(stop.workerPid).."/"..decimal(stop.incarnation) and seen[key],"original worker shutdown lacks its actual native lifetime file")
    end
    for _,event in pairs(obs.journal) do
        if event.kind=="workerLost" then
            authority(host,obs,event,"workerLost")
            local pid=event.workerPid~=nil and event.workerPid~=json.purenull and decimal(event.workerPid) or nil
            local key=pid and pid.."/"..obs.decimal(event.incarnation)
            if not key or not seen[key] then table.insert(report.unobservedAttempts,event) end
        end
    end
    assert(parent_birth and source_id,"native worker process lifetime source unavailable")
    assert(not host.birthId or host.birthId==parent_birth,"original retained Host birth contradicts native worker collector")
    -- This is the collector's actual parent identity from the original fixed
    -- Host-configured source, never a PID/time-derived reconstruction.
    report.host={pid=host.pid,birthId=parent_birth,sourceId=source_id,run=host.run,session=host.session,
        identity=host.identity,nativeCapture=host.native_capture,authorityRef=header.originalRef,
        runningRef=path.join(host.directory,"running.json"),terminalRef=path.join(host.directory,"terminal.json"),
        clock=source_clock,sourceClock=source_clock}
    report.workerEvidence={host=report.host,processes=normal,starts=normal_starts,stops=normal_stops}
    return report
end
