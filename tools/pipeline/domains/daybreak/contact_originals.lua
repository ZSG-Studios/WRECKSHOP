-- Original local developer encounter diagnostics only. No process operation,
-- baseline inference, slot assignment or independent review is performed here.
local function digits(value,zero)
    local raw
    if type(value)=="number" then
        assert(value>=0 and value<=9007199254740991 and value%1==0,"imprecise original contact number")
        raw=string.format("%.0f",value)
    elseif type(value)=="table" then raw=value[false] end
    assert(type(raw)=="string" and (raw=="0" or raw:match("^[1-9]%d*$")) and
        (#raw<20 or #raw==20 and raw<="18446744073709551615") and (zero or raw~="0"),
        "missing or nonnumeric original contact identity")
    return raw
end
local function same(a,b,zero) return digits(a,zero)==digits(b,zero) end
local function ordinary(file)
    assert(type(file)=="string" and path.is_absolute(file) and not file:find("%z"),"original contact path unavailable")
    for part in file:gmatch("[^/\\]+") do assert(part~="." and part~="..","nonordinary contact component") end
    local current=file
    while current~=path.directory(current) do assert(not os.islink(current),"redirected original contact source");current=path.directory(current) end
end
local function prefix(state,file,closed)
    ordinary(file)
    if not os.isfile(file) then assert(not closed,"closed original contact source missing");return end
    local size=os.filesize(file)
    assert(type(size)=="number" and size>=0 and size<=67108864,"original contact source oversized")
    local raw=io.readfile(file,{encoding="binary"})
    assert(type(raw)=="string" and #raw>=size and #raw<=67108864 and os.filesize(file)>=#raw,
        "original contact source shrank or exceeded its bound during read")
    local prior=state.files[file]
    assert(not prior or raw:sub(1,#prior)==prior,"retained original contact prefix changed or truncated")
    local ending=raw:match(".*()\n")
    local complete=ending and raw:sub(1,ending) or ""
    assert(#raw-#complete<=65536,"oversized incomplete contact row")
    assert(not closed or #complete==#raw,"unterminated closed contact source")
    state.files[file]=complete
    return complete
end
local function rows(data,raw,file)
    if not raw or raw=="" then return end
    local out={}
    for line in raw:gmatch("([^\n]*)\n") do
        local original=line;line=line:gsub("\r$","")
        assert(#line>0 and #line<=65536 and not line:find("[\r%z]"),"malformed original contact row")
        local row=data.decode(line,"original contact occurrence")
        assert(data.is_object(row) and row.originalRef==nil and row.originalRaw==nil,"invalid original contact row object")
        local n=#out+1
        out[n]={row=row,line=n,ref=file..":"..n,raw=original}
    end
    return out
end
local function header(row,kind,record,selection)
    assert(row.kind==kind and row.schemaVersion==1 and same(row.runId,selection.Run) and
        same(row.sessionId,selection.Session) and same(row.process,record.identity) and
        (kind~="capture" or row.role=="client"),"foreign original contact capture header")
end
local function occurrence(list,closed,authority)
    local footer
    for i=2,#list do
        local row=list[i].row
        if row.kind=="end" then
            assert(closed and i==#list and not footer and row.droppedRecords==0 and
                row.attempted==#list-2 and row.written==row.attempted,"incomplete original contact footer")
            if authority then assert(row.complete==true and row.stopComplete==true and row.incompleteTicks==0,"incomplete original authority closure") end
            footer=row
        else
            assert(not footer and row.kind~="capture" and row.kind~="authorityCapture" and
                same(row.sequence,i-1) and (closed or row.kind~="hostStop"),"original contact occurrence order differs")
            if not authority then digits(row.elapsedNs,true) end
        end
    end
    assert(not closed or footer,"original contact footer missing")
end
local function unique(current,value,label) assert(not current,"ambiguous original "..label);return value end
local function compare(prior,current)
    for _,key in ipairs({"Process","Peer","Epoch","Player","SlotSequence","SlotTick","ConnectedSequence",
        "ConnectedElapsedNs","ConnectedLocalEntity","ConnectedLocalId"}) do
        assert(same(prior[key],current[key],key=="ConnectedElapsedNs" or key=="ConnectedLocalEntity" or key=="ConnectedLocalId"),
            "original contact registration changed: "..key)
    end
    for _,key in ipairs({"RunId","Participant","SlotReviewRef","SlotWitnessRef","ClientCaptureRef","ConnectedRef",
        "ScriptSha256","ScriptLoadedRef"}) do assert(prior[key]==current[key],"original contact source reference changed: "..key) end
end

function read(owner,role,closed)
    assert(type(owner)=="table" and (role=="A" or role=="B") and type(closed)=="boolean","original contact reader context missing")
    local obs,records,selection,scenario=assert(owner.obs),assert(owner.records),assert(owner.selection),assert(owner.scenario)
    local data=assert(obs.data);local host,record=assert(records.Host),assert(records[role])
    assert(selection.Mode=="ContactDenial" and type(selection.RunId)=="string" and selection.RunId:match("%S") and
        type(selection.SlotReviewRef)=="string" and selection.SlotReviewRef:match("%S") and scenario.Selection and
        scenario.Selection.RunId==selection.RunId and scenario.Plan and scenario.Plan.ClientA and
        host.role=="Host" and record.role==role and record.attempt==1 and
        same(host.identity,selection.HostProcess) and same(host.run,selection.Run) and same(record.run,selection.Run) and
        same(host.session,selection.Session) and same(record.session,selection.Session) and
        not same(host.identity,record.identity),"unrelated original contact scope")
    owner.contactOriginals=owner.contactOriginals or {files={},roles={}}
    local state=owner.contactOriginals
    if not state.scope then
        state.scope={}
        for _,key in ipairs({"RunId","Run","Session","HostProcess","PlayerA","PlayerB","SlotReviewRef","VectorSha256"}) do state.scope[key]=selection[key] end
        state.scope.ScriptSha256=scenario.Plan.ClientA.Sha256
        state.originalRecords={}
    end
    for _,key in ipairs({"Run","Session","HostProcess","PlayerA","PlayerB"}) do
        assert(same(state.scope[key],selection[key]),"original contact selected identity changed")
    end
    for _,key in ipairs({"RunId","SlotReviewRef","VectorSha256"}) do assert(state.scope[key]==selection[key],"original contact selection reference changed") end
    assert(state.scope.ScriptSha256==scenario.Plan.ClientA.Sha256,"original anchored contact script changed")
    local custody=state.originalRecords[role]
    if not custody then
        custody={record=record,host=host,capture=record.capture,authority=host.authority,pid=record.pid,native_capture=record.native_capture}
        state.originalRecords[role]=custody
    end
    assert(custody.record==record and custody.host==host and custody.capture==record.capture and
        custody.authority==host.authority and custody.pid==record.pid and custody.native_capture==record.native_capture,
        "original contact child or source custody substituted")
    local prior=state.roles[role]
    if role=="A" and not prior then
        assert(not closed and not records.B,"original A prefix was not retained before passive B")
    end
    local host_raw=prefix(state,assert(host.authority),closed)
    local client_raw=prefix(state,assert(record.capture),closed)
    local journal=rows(data,host_raw,host.authority);local capture=rows(data,client_raw,record.capture)
    if not journal or not capture then assert(not closed,"closed original contact headers missing");return end
    header(journal[1].row,"authorityCapture",host,selection);header(capture[1].row,"capture",record,selection)
    occurrence(journal,closed,true);occurrence(capture,closed,false)
    local connected,loaded
    for i=2,#capture do
        local item=capture[i];local row=item.row
        if row.kind=="gamePeerConnected" then
            digits(row.localId,true);digits(row.localEntity,true)
            connected=unique(connected,item,"client Connected occurrence")
        elseif row.kind=="gameScriptLoaded" then
            assert(role=="A" and not connected and same(row.hostProcess,selection.HostProcess) and
                row.sha256==scenario.Plan.ClientA.Sha256,"foreign or late original loaded script")
            loaded=unique(loaded,item,"loaded script occurrence")
        elseif row.kind=="link" and row.phase=="input" then assert(role=="A","passive B recorded input") end
    end
    if not connected or role=="A" and not loaded then assert(not closed,"closed original Connected/script observation missing");return end
    local assigned
    for i=2,#journal do
        local item=journal[i];local row=item.row
        if row.kind=="gamePlayerSlot" then
            for _,key in ipairs({"peer","player","epoch","slot","tick"}) do digits(row[key],false) end
            digits(row.remoteId,true)
            if same(row.remoteId,connected.row.localId,true) then assigned=unique(assigned,item,"native slot for original Connected identity") end
        end
    end
    if not assigned then assert(not closed,"closed original native slot missing");return end
    local fact,peer=assigned.row,connected.row
    -- The occurrence establishes association first; the requested role/player
    -- checks can only reject a mismatched actual assignment, never derive one.
    assert(same(fact.slot,role=="A" and 1 or 2) and same(fact.player,selection["Player"..role]),
        "actual native assignment differs from the reviewed requested participant")
    local registration={RunId=selection.RunId,Participant=role..":1",Process=record.identity,Player=fact.player,
        Peer=fact.peer,Epoch=fact.epoch,SlotReviewRef=selection.SlotReviewRef,SlotWitnessRef=assigned.ref,
        SlotSequence=fact.sequence,SlotTick=fact.tick,ClientCaptureRef=record.capture,ConnectedRef=connected.ref,
        ConnectedSequence=peer.sequence,ConnectedElapsedNs=peer.elapsedNs,ConnectedLocalEntity=peer.localEntity,ConnectedLocalId=peer.localId}
    if loaded then
        registration.ScriptSha256=loaded.row.sha256;registration.ScriptLoadedRef=loaded.ref
        registration.ScriptLoadedSequence=loaded.row.sequence;registration.ScriptLoadedElapsedNs=loaded.row.elapsedNs
    end
    if prior then compare(prior.Registration,registration) end
    local other=state.roles[role=="A" and "B" or "A"]
    if other then
        local r=other.Registration
        assert(not same(r.Process,registration.Process) and not same(r.Peer,registration.Peer) and
            not same(r.Epoch,registration.Epoch) and not same(r.Player,registration.Player) and
            not same(r.ConnectedLocalId,registration.ConnectedLocalId,true) and r.ClientCaptureRef~=registration.ClientCaptureRef,
            "ContactDenial participants alias an original occurrence")
    end
    local result={Registration=registration,Slot=assigned,Connected=connected,Loaded=loaded,
        AuthorityPrefix=host_raw,CapturePrefix=client_raw}
    if role=="A" then result.OriginalA={RunId=selection.RunId,Participant="A:1",Slot=1,Player=fact.player,
        Process=record.identity,SlotReviewRef=selection.SlotReviewRef,SlotWitnessRef=assigned.ref,ScriptSha256=loaded.row.sha256} end
    if not prior then state.roles[role]=result end
    return result
end