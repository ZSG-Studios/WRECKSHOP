-- Join the three closed, clean child supervisors while the independent
-- contact clock is still open. Its terminal observation is checked separately.
local here = os.scriptdir()
local sources = import("sources",{rootdir=path.join(here,"../gameplay/session"),anonymous=true})
local streams = import("streams",{rootdir=here,anonymous=true})
local process = import("process",{rootdir=here,anonymous=true})
local control = import("client_control",{rootdir=here,anonymous=true})
local null = import("core.base.json",{anonymous=true}).purenull
local roles = {"Host","A","B"}

local function text(value)
    return type(value) == "string" and value:match("%S")
end

local function digest(file)
    assert(os.isfile(file) and not os.islink(file),"Missing original contact lifetime source")
    return hash.sha256(file):upper()
end

local function marker(data,root,leaf,pin)
    assert(sources.pin(pin),"Missing original supervisor pin")
    local bytes = sources.read(path.join(root,leaf),pin,false,1048576)
    local row = data.decode(bytes,leaf)
    assert(row.schema == 1,"Unexpected supervisor marker")
    return row,leaf .. "#" .. pin
end

local function supervisor(data,root,role,capture,image)
    local leaf = role .. "/supervisor.json"
    local file = path.join(root,leaf)
    local pin = digest(file)
    local row = data.read(file)
    assert(digest(file) == pin and row.host == "windows" and row.target == "windows" and
           row.capture == capture and row.sha256:upper() == image,"Different original contact supervisor")
    return leaf .. "#" .. pin
end

local function active_clock(ctx,data,attempt,sel,domain)
    local record,scope = ctx.launch_record,ctx.contact_scope_observation
    local clock,root = record.contactClock,ctx.work_dir
    local running,ref = marker(data,root,"contact-clock/running.json",clock.runningSha256)
    local start,observation = marker(data,root,"contact-clock/clock-start.json",clock.startSha256)
    assert(attempt and not attempt.role and not attempt.closed and attempt.capture == clock.capture and
           attempt.runningSha256 == clock.runningSha256 and running.capture == clock.capture and
           running.pid == clock.pid and not clock.closed and scope.Owner == record and
           scope.Platform == "Windows" and scope.Clock == "QPC" and scope.Token == clock.token and
           scope.Frequency == clock.frequency and scope.DomainRef == clock.domainRef and
           scope.ObservationRef == observation and clock.observationRef == observation and
           start.platform == scope.Platform and start.clock == scope.Clock and start.phase == "start" and
           start.pid == running.pid and start.capture == running.capture and start.reservation == clock.reservation and
           start.observation == clock.observation and start.counter == clock.startCounter and
           start.frequency == clock.frequency and start.token == clock.token and
           clock.domainRef == "Windows/QPC/" .. start.observation,"Changed original contact clock")
    assert(sel.WindowsInstance == scope.Token and sel.QpcDomainRef == scope.DomainRef and
           domain.Platform == scope.Platform and domain.Clock == scope.Clock and domain.Frequency == scope.Frequency and
           domain.DomainRef == scope.DomainRef and domain.RunId == sel.RunId and domain.Run == sel.Run and
           domain.Session == sel.Session and domain.HostProcess == sel.HostProcess and domain.VerifiedSameBoot == nil,
           "Unmatched contact scope or premature same-boot claim")
    for _,name in ipairs({"terminal.request","clock-terminal.json","exit.json","terminal.json","observation-failed.json"}) do
        assert(not os.exists(path.join(root,"contact-clock",name)),"Contact observer already ended")
    end
    assert(sources.pin(clock.imageSha256) and digest(path.join(root,"wreckshop-launch.exe")) == clock.imageSha256,
           "Changed original contact supervisor image")
    return {StartRef=ref,ObservationRef=observation,DomainRef=scope.DomainRef,Frequency=scope.Frequency,
            ImageSha256=clock.imageSha256,SupervisorRef=supervisor(data,root,"contact-clock",running.capture,clock.imageSha256),
            NativePid=running.pid,NativeCapture=running.capture,WindowsInstance=scope.Token}
end

local function participant(data,root,attempt,role,pending,inputs,image)
    local host = role == "Host"
    local who = host and role or role .. ":1"
    local sel = pending.Selection
    local stop = attempt.stop
    local dir = path.join(root,role)
    assert(attempt.role == role and attempt.directory == role and attempt.attempt == 1 and
           attempt.closed == true and attempt.cleanup_failed == false and attempt.substep == "complete" and
           attempt.code == 0 and attempt.outer == 0 and stop.code == 0 and stop.capture == attempt.capture and
           stop.verdict == (host and "host-complete" or "client-local-disconnect") and
           stop.terminalSha256 == attempt.terminal_sha256:upper() and os.isdir(dir) and not os.islink(dir),
           "Missing original clean contact stop for " .. role)
    local start,start_ref = marker(data,root,role .. "/running.json",attempt.runningSha256)
    local exit,exit_ref = marker(data,root,role .. "/exit.json",attempt.exitSha256)
    local term,term_ref = marker(data,root,role .. "/terminal.json",stop.terminalSha256)
    local pid,capture = attempt.pid,attempt.capture
    assert(type(pid) == "number" and pid > 0 and pid <= 4294967295 and pid % 1 == 0 and
           type(capture) == "string" and #capture == 32 and capture:match("^%x+$") and
           start.pid == pid and exit.pid == pid and term.pid == pid and
           start.capture == capture and exit.capture == capture and exit.code == 0 and
           exit.birthId == attempt.birthId and exit.exitTime == attempt.exitTime and
           control.earlier(exit.birthId,exit.exitTime) and exit.startedAt == attempt.startedAt and
           exit.exitedAt == attempt.exitedAt and exit.startedAt < exit.exitedAt,
           "Unmatched original Windows contact incarnation")
    assert(term.code == 0 and term.timed_out == false and term.cancelled == false and
           term.cleanup_failed == false and term.accounting_complete == true and term.started >= 1 and
           term.held == false and data.is_array(term.remaining) and #term.remaining == 0 and
           not term.simulated_crash,"Contact process accounting or exit incomplete")
    assert(process.post_stop_job_empty(term,pid,capture),"Contact post-stop job empty unconfirmed")
    local logs = {}
    local drained = streams.tracker(data,capture)(term.capture_status,pid,term.elapsed_ms,true)
    for index,item in ipairs(drained) do
        local observed = attempt.streams[index]
        local file = path.join(dir,item.name .. ".log")
        assert(observed.name == item.name and observed.state == "closed" and observed.bytes == item.bytes and
               os.filesize(file) == item.bytes,"Changed original contact stream extent")
        logs[item.name] = {Bytes=item.bytes,Sha256=digest(file)}
    end
    local process,ref,source
    if host then
        process,ref,source = sel.HostProcess,pending.Anchor.HostObservationRef,pending.Authority
        assert(ref == inputs.Anchor.HostObservationRef and ref == inputs.Evidence.HostObservationRef and
               source.Path == path.join(root,"Host.trace.jsonl.authority.jsonl"),"Unmatched contact Host source")
    else
        local client,binding,line = pending[role],inputs.Binding.Roles[role],inputs.Evidence.OriginalLines[role]
        local registration = client.Registration
        process,ref,source = binding.Process,registration.ClientCaptureRef,client.Capture
        assert(registration.Participant == who and registration.Process == process and line.Process == process and
               line.SourceRef == ref and binding.Epoch == stop.epoch and binding.Attempt == 1 and
               source.Path == path.join(root,role .. ".trace.jsonl") and client.Log.Path == path.join(dir,"stdout.log") and
               client.Log.Sha256 == logs.stdout.Sha256,"Unmatched contact client source")
    end
    assert(text(ref) and sources.positive(process) and sources.pin(source.Sha256),"Missing contact capture reference")
    local first = sources.read(source.Path,source.Sha256,true,67108864)
    local header = data.decode(first,"contact participant header")
    assert(header.schemaVersion == 1 and header.runId == sel.Run and header.sessionId == sel.Session and
           header.process == process and ((host and header.kind == "authorityCapture") or
           (not host and header.kind == "capture" and header.role == "client")),"Contact process header differs")
    return {Participant=who,Process=process,NativePid=pid,NativeCapture=capture,CaptureRef=ref,
            SupervisorRef=supervisor(data,root,role,capture,image),
            SourceSha256=source.Sha256,BirthId=exit.birthId,ExitTime=exit.exitTime,StartRef=start_ref,
            ExitRef=exit_ref,TerminalRef=term_ref,DrainRef=term_ref.."/capture_status",Logs=logs,
            IncarnationRef=exit_ref.."/birthId"}
end

function collect(ctx,data,pending,inputs,capture_ref)
    local record,sel = ctx.launch_record,pending.Selection
    local binding,evidence = inputs.Binding,inputs.Evidence
    assert(record.command == "live-session" and record.host == "windows" and record.target == "windows" and
           sel.Mode == "ContactDenial" and text(capture_ref) and
           pending.CaptureRef == null and binding.Run == sel.Run and
           binding.Session == sel.Session and binding.HostProcess == sel.HostProcess and
           inputs.Anchor.RunId == sel.RunId and evidence.BaselineOrderRef == sel.QpcDomainRef,
           "Missing original contact reservation")
    local ordered,observer = {},nil
    for _,attempt in ipairs(record.processes) do
        if attempt.directory == "contact-clock" then
            assert(not observer and #ordered == 0,"Repeated or late contact observer")
            observer = attempt
        elseif attempt.role then
            assert(observer and attempt.role == roles[#ordered+1],"Unexpected contact participant order")
            table.insert(ordered,attempt)
        end
    end
    assert(#ordered == 3,"Expected exactly the original three contact participants")
    local clock = active_clock(ctx,data,observer,sel,evidence.QpcOrder.Domain)
    local children,captures,seen = {},{},{}
    local function unique(key)
        assert(not seen[key],"Reused original contact identity")
        seen[key] = true
    end
    unique(clock.NativePid)
    unique("native:" .. clock.NativeCapture:lower())
    local order = data.array()
    for index,attempt in ipairs(ordered) do
        local row = participant(data,ctx.work_dir,attempt,roles[index],pending,inputs,clock.ImageSha256)
        unique(row.NativePid)
        unique("native:" .. row.NativeCapture:lower())
        unique("reference:" .. row.CaptureRef:lower())
        unique("reference:" .. row.IncarnationRef:lower())
        for _,other in pairs(children) do
            assert(other.Process ~= row.Process and control.earlier(other.BirthId,row.BirthId) and
                   control.earlier(row.ExitTime,other.ExitTime),"Contact participant continuity differs")
        end
        children[row.Participant],captures[row.Participant] = row,row.CaptureRef
        table.insert(order,row.Participant)
    end
    -- This reference points to the actual source comparison performed above.
    -- It is neither an external review signature nor a gameplay decision.
    local file = "contact-lifetime-sources.json"
    local target = path.join(ctx.work_dir,file)
    local proof = {SchemaVersion=1,Kind="original-contact-launcher-source-comparison",RunId=sel.RunId,
        Run=sel.Run,Session=sel.Session,CaptureRef=capture_ref,Clock=clock,Participants=children,
        StartOrder=order,Continuity={Host=children.Host.ExitRef,A=children["A:1"].ExitRef,B=children["B:1"].ExitRef}}
    data.write(target,proof)
    local ref = file .. "#" .. digest(target)
    local launcher,scope = ref .. "/Participants",ref .. "/Clock"
    for _,child in pairs(children) do child.LauncherRef = launcher end
    local lifetime = {RunId=sel.RunId,Run=sel.Run,Session=sel.Session,CaptureRef=capture_ref,Children=children,
        ReviewRef=ref,LauncherRef=launcher,ScopeRef=scope,StartRef=ref.."/StartOrder",
        ContinuityRef=ref.."/Continuity",TerminalRef=children.Host.TerminalRef,DrainRef=children.Host.DrainRef}
    local shared = {RunId=sel.RunId,Run=sel.Run,Session=sel.Session,CaptureRef=capture_ref,
        LifetimeReviewRef=ref,LauncherRef=launcher,ScopeRef=scope,Platform="Windows",Clock="QPC",
        ObservationRef=clock.ObservationRef,DomainRef=clock.DomainRef,WindowsInstance=clock.WindowsInstance,
        Captures=captures}
    return lifetime,shared
end
