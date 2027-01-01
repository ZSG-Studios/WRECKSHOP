-- Independent public source comparison, not a guest-read assessment.
-- BEFORE live-normalize an independent reviewer must retain request.RunId,
-- SessionId, exact Sources, LogDirectory and Observations={Path,Sha256}.
-- That pinned document contains RunId,SessionId,Sources and Originals: an
-- array of {Path=<original directory-relative file>,Sha256=<observed hash>}.
-- Required originals include launcher.json, contact-lifetime-sources.json,
-- clock-start/clock-terminal and running/exit/terminal/supervisor for the
-- clock observer and Host/A/B. Sources must include the independently read
-- setup/read/cue digests. Existing originals and real independent custody are
-- prerequisites; this module creates none. Random labels and caller boot or
-- review booleans supply no proof. ReadReview belongs to the separate owner.
local function same(data,a,b)
    if a==b then return end
    assert((data.is_object(a) and data.is_object(b)) or (data.is_array(a) and data.is_array(b)),
        "Different independently retained contact value")
    for k,v in pairs(a) do same(data,v,b[k]) end
    for k in pairs(b) do assert(a[k]~=nil,"Extra independent contact field") end
end
local function decimal(v)
    assert(type(v)=="string" and v:match("^[1-9]%d*$") and
        (#v<20 or (#v==20 and v<="18446744073709551615")),
        "Missing original native lifetime timestamp")
    return v
end
local function before(a,b)
    a,b=decimal(a),decimal(b)
    return #a<#b or (#a==#b and a<b)
end
-- The optional reader is an in-process unit-test dependency, like src/data,
-- never a request/JSON field. Ordinary seven-argument callers always use the
-- fixed original-source normalizer below.
function verify(ctx,request,contact,directory,src,data,dir,normalize_reader)
    assert(normalize_reader==nil or type(normalize_reader)=="function","Invalid contact normalization reader")
    assert(data.is_object(request) and data.is_object(contact) and
        contact.Scope=="windows-live-contact-denial" and contact.Status=="public-observations-only" and
        contact.GuestVerdict=="Missing-Daybreak" and request.RunId==contact.RunId and
        request.SessionId==contact.SessionId,"Different independent contact review")
    same(data,request.Sources,contact.Sources)
    for _,key in ipairs({"ReadEvidenceSha256","SetupSha256","CueCoverageSha256"}) do
        assert(src.pin(request.Sources[key]),"Missing independent original contact pin")
    end
    local ref=request.Observations
    assert(data.is_object(ref) and src.pin(ref.Sha256),"Missing independent observation document")
    local raw=src.read(ref.Path,ref.Sha256,false,1048576)
    local observations=data.decode(raw,"independent contact observations")
    assert(observations.RunId==request.RunId and observations.SessionId==request.SessionId and
        data.is_array(observations.Originals),"Different independent observation identity")
    same(data,observations.Sources,request.Sources)
    local files,documents={},{}
    local root=path.absolute(directory)
    for _,item in ipairs(observations.Originals) do
        assert(not ctx.cancelled() and data.is_object(item) and type(item.Path)=="string" and
            not path.is_absolute(item.Path) and not item.Path:find("\\",1,true) and
            not item.Path:find(":",1,true) and not item.Path:find("%z") and
            not item.Path:match("^/") and src.pin(item.Sha256),"Invalid independent source reference")
        for part in item.Path:gmatch("[^/]+") do assert(part~=".." and part~=".","Escaping independent source") end
        assert(not files[item.Path],"Repeated independent source")
        local file=path.join(root,item.Path)
        files[item.Path]={file=file,sha=item.Sha256,raw=src.read(file,item.Sha256,false,67108864)}
    end
    local function document(name)
        local item=assert(files[name],"Missing independently retained original "..name)
        if not documents[name] then documents[name]=data.decode(item.raw,name) end
        return documents[name]
    end
    local launcher=document("launcher.json")
    assert(files["launcher.json"].sha==contact.Sources.LauncherSha256 and
        launcher.runId==request.RunId and launcher.sessionId==request.SessionId,"Different original launcher")
    document("contact-lifetime-sources.json")
    document("contact-clock/clock-start.json");document("contact-clock/clock-terminal.json")
    -- Actual native birth/exit FILETIMEs establish containment in the same
    -- original live observer, rather than treating its random token as boot ID.
    local observer=document("contact-clock/exit.json")
    local observer_start=document("contact-clock/running.json")
    local observer_terminal=document("contact-clock/terminal.json")
    document("contact-clock/supervisor.json")
    assert(observer.pid==observer_start.pid and observer.capture==observer_start.capture and
        observer_terminal.pid==observer.pid and before(observer.birthId,observer.exitTime),
        "Missing continuous original observer lifetime")
    for _,role in ipairs({"Host","A","B"}) do
        local start=document(role.."/running.json")
        local exit=document(role.."/exit.json")
        local terminal=document(role.."/terminal.json")
        document(role.."/supervisor.json")
        assert(start.pid==exit.pid and start.capture==exit.capture and terminal.pid==exit.pid and
            before(observer.birthId,exit.birthId) and before(exit.birthId,exit.exitTime) and
            before(exit.exitTime,observer.exitTime),"Original participant outside observed shared lifetime")
    end
    -- Reuse the strict read-only original-source reader, not lifecycle's
    -- caller-associated VerifiedSameBoot flag. It also reopens presenter lines,
    -- complete captures, supervisor/drain records and QPC interval endpoints.
    assert(type(request.LogDirectory)=="string","Missing original log directory")
    local reader=normalize_reader or import("contact.normalize",{rootdir=dir,anonymous=true}).run
    local reopened=reader(ctx,
        {["log-directory"]=request.LogDirectory},root,src,data,dir)
    same(data,reopened,contact)
    for _,item in pairs(files) do src.read(item.file,item.sha,false,67108864) end
    src.read(ref.Path,ref.Sha256,false,1048576)
    assert(not ctx.cancelled(),"Independent contact review cancelled")
    return {Result="pass",Scope="windows-live-contact-denial",RunId=request.RunId,
        SessionId=request.SessionId,EvidenceSha256=ref.Sha256,GuestVerdict="Missing-Daybreak"}
end
