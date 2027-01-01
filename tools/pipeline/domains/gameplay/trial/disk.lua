-- These four pinned documents are inert public fixtures. Generated files are
-- confined to the selected case and always re-read from the recorded bytes.
local pins = {
    Manifest="0AD1718397D8EE3D82B5D3C5AE254543ADA0EF258128AA3A726A5DACA3528240",
    References="0958881855E93684804FDDEBCEFDABBB567AD57E95D32EB983388BB6B994CC0A",
    zero="BA6E135CB90FC214E49D772A829BB9BC83AAF7FA31662F94BF930F18546DB471",
    impaired="C9F606062C3E10AEAE7607790D70DB86572D847143E746F4D86D0782E7D9B6EC"
}

local function bytes(file)
    local f=io.open(file,"rb")
    local data=f:read("*a")
    f:close()
    return data
end

local function save(work,name,data)
    local file=path.join(work,name)
    assert(not os.exists(file) and not os.islink(file),"preserving existing trial evidence "..name)
    local f=io.open(file,"wb")
    f:write(data)
    f:close()
    assert(bytes(file)==data,"failed writing trial evidence "..name)
    return {file=file,sha=hash.sha256(file):upper()}
end

local function encode(p,value)
    return p.json.encode(value,{pure=true,orderkeys=true})
end

local function check_keys(value)
    if type(value)~="table" then return end
    local seen={}
    for k,v in pairs(value) do
        if type(k)=="string" then
            local canonical=k:lower()
            assert(not seen[canonical],"case-aliased trial field "..k)
            seen[canonical]=true
        end
        check_keys(v)
    end
end

local function decode(p,raw)
    local value=p.data.decode(raw,"trial evidence")
    assert(p.data.is_object(value),"expected one trial JSON document")
    check_keys(value)
    return value
end

local function document(p,file)
    assert(os.isfile(file.file) and not os.islink(file.file) and hash.sha256(file.file):upper()==file.sha,
        "trial document digest differs")
    local result=decode(p,bytes(file.file))
    assert(hash.sha256(file.file):upper()==file.sha,"changed trial evidence during readback")
    return result
end

local function load_pair(p,root)
    local result={}
    for name,pin in pairs(pins) do
        local file=path.join(root,"tools/live/gameplay/paired-fixtures/positive",name..".json")
        result[name]=document(p,{file=file,sha=pin})
    end
    return result
end

local function lines(p,file,role)
    local data=bytes(file.file)
    if hash.sha256(file.file):upper()~=file.sha then return nil,role.." original bytes differ" end
    if (role=="Authority" or role=="Worker") and data:sub(-1)~="\n" then
        return nil,"Incomplete observation log line"
    end
    assert(#data>0 and #data<=67108864,"invalid trial log length")
    local client=role=="A" or role=="B"
    if client and data:sub(-1)~="\n" then data=data.."\n" end
    local rows={}
    for line in data:gmatch("([^\n]*)\n") do
        assert(#line<=65536,"oversized original record")
        if client then table.insert(rows,line)
        else table.insert(rows,decode(p,line)) end
    end
    assert(#rows>0,"empty trial source")
    return rows
end

-- FILETIME values stay decimal strings. Only the whole seconds fit in
-- the launcher's numeric clock without losing the final seven digits.
local function utc(token)
    assert(type(token)=="string" and #token>=18 and #token<=19 and token:match("^[1-9]%d*$"),
        "Invalid selected process time")
    local seconds=tonumber(token:sub(1,-8))-11644473600
    assert(seconds>=0 and seconds<253402300800,"Selected process time out of range")
    return os.date("!%Y-%m-%dT%H:%M:%S",seconds).."."..token:sub(-7).."Z"
end

-- The launcher and the independent reader provide their own pinned bytes
-- and lossless decoders. Neither the Worker log nor the Host journal can
-- substitute for the original start and exit on the same child handle.
function worker_lifetime(h,host,w,run,raw,sha,decode_row,identifier)
    local leaf="worker.log.lifetime-1.jsonl"
    local r=w.lifetime
    assert(#raw<=131072 and r.sourceLeaf==leaf and r.sha256==sha,
        "Selected Worker lifetime source or digest differs")
    local first,last=raw:match("^([^\r\n]+)\n([^\r\n]+)\n$")
    assert(first and last,"Expected exactly two complete selected Worker lifetime records")
    local start,finish=decode_row(first),decode_row(last)
    assert(host.role=="Host" and host.attempt==1 and host.stop=="Clean" and host.exit==0 and
        w.role=="Worker" and w.run==run and w.host==host.identity and w.incarnation==1 and w.exit==0 and
        type(host.pid)=="number" and h.integer(host.pid) and host.pid<=4294967295 and
        type(w.pid)=="number" and h.integer(w.pid) and w.pid<=4294967295 and w.pid~=host.pid and
        w.parentPid==host.pid and w.parentBirthId==host.birthId and w.parentStartedAt==host.startedAt,
        "Selected Worker belongs to a different Host or leg")
    -- The two GetProcessTimes births may share one FILETIME tick. The
    -- original parent handle observation and the worker's own order still bind.
    assert(host.startedAt==utc(host.birthId) and host.exitedAt==utc(host.exitTime) and
        w.startedAt==utc(w.birthId) and w.exitedAt==utc(w.exitTime) and identifier(w.birthId)==w.identity and
        host.startedAt<=w.startedAt and w.startedAt<w.exitedAt and w.exitedAt<=host.exitedAt,
        "Selected Worker birth or exit differs from its original Host lifetime")
    local origin={schema=1,sourceId="windows-host-"..h.decimal(host.pid).."-"..host.birthId,
        parentPid=host.pid,parentBirthId=host.birthId,pid=w.pid,birthId=w.birthId,incarnation=1}
    assert(h.equal(start,h.clone(origin,{event="started",startSequence=1,startedRef=leaf.."#1"})) and
        h.equal(finish,h.clone(origin,{event="exited",exitSequence=2,exitedRef=leaf.."#2",
            exited=w.exitTime,exitCode=0})),"Selected Worker native start and exit differ")
    assert(r.exitCode==finish.exitCode and r.sourceId==start.sourceId and r.startedRef==start.startedRef and
        r.exitedRef==finish.exitedRef and r.startSequence==start.startSequence and r.exitSequence==finish.exitSequence,
        "Selected Worker lifetime does not cite the original pair")
    for _,key in ipairs({"pid","birthId","parentPid","parentBirthId","incarnation","sourceId","startSequence",
                         "exitSequence","startedRef","exitedRef","startedAt","exitedAt","exitTime"}) do
        assert(w[key]==r[key],"Selected Worker lifetime differs in "..key)
    end
end

function worker_rows(h,worker,rows)
    local footer=rows[#rows]
    if not h.matches(footer,{kind="worker_footer",complete=true}) or footer.sequence~=nil then
        return nil,"Missing complete final worker footer"
    end
    assert(footer.schemaVersion==1,"wrong worker footer schema")
    for _,k in ipairs({"pid","incarnation"}) do
        if not h.integer(footer[k]) or footer[k]~=worker[k] then return nil,"Worker footer differs in "..k end
    end
    table.remove(rows)
    for _,r in ipairs(rows) do
        if r.kind~="worker_completion" then return nil,"Unexpected row before final worker footer" end
    end
    if footer.droppedRecords~=0 or footer.writtenRecords~=#rows or footer.attemptedRecords~=#rows then
        return nil,"Incomplete producer accounting"
    end
    for i,r in ipairs(rows) do
        if r.sequence~=i then return nil,"Missing or repeated producer sequence" end
    end
    return rows
end

local function write_worker(p,work,leg,w,s)
    local h,op=p.common,s.operation
    local rows=h.clone(w.rows)
    local endrow={kind="worker_footer",schemaVersion=1,pid=w.pid,incarnation=w.incarnation,
        attemptedRecords=#rows,writtenRecords=#rows,droppedRecords=0,complete=true}
    if op=="worker-dropped-record" then endrow.droppedRecords=s.dropped
    elseif op=="worker-wrong-total" then endrow.writtenRecords=#rows+1
    elseif op=="worker-wrong-process-id" then endrow.pid=endrow.pid+1
    elseif op=="worker-sequence-gap" then rows[1]=h.clone(rows[1],{sequence=s.sequence}) end
    if op=="worker-midstream-footer" then table.insert(rows,1,endrow)
    elseif op~="worker-missing-footer" then table.insert(rows,endrow) end
    if op=="worker-duplicate-footer" then table.insert(rows,endrow) end
    local text={}
    for _,row in ipairs(rows) do table.insert(text,encode(p,row)) end
    local body=table.concat(text,"\n")..(op=="worker-unterminated-footer" and "" or "\n")
    local file=save(work,leg.."-Worker.log",body)
    if op=="worker-stale-bytes" then
        local out=io.open(file.file,"ab")
        out:write(" ")
        out:close()
    elseif op=="worker-unterminated-footer" then
        -- Independent framing rule for the general observation reader.
        local observed=bytes(file.file)
        assert(#observed>0 and #observed<=67108864 and observed:byte(-1)~=10,
            "expected the general observation reader to reject the last line")
    end
    return file
end

local function expand(p,docs,leg,s,work)
    local h,x,m,r=p.common,docs[leg],docs.Manifest[leg],docs.References[leg]
    local files={}
    local launch={Offers={}}
    for _,key in ipairs({"Profile","Feature","ProtocolSchema","SegmentAnchorTick","Launcher","Origins","Identity"}) do
        launch[key]=x[key]
    end
    for i=0,4 do
        local tick=m.Anchor+i
        table.insert(launch.Offers,{Action="right",QASourceTick=tick,LastOfferConfirmedTick=tick,
            EligibleTick=tick-4,TargetTick=tick+12})
    end
    for _,role in ipairs({"A","B"}) do
        local client=h.clone(x["Client"..role])
        files[role]=save(work,leg.."-"..role..".log",table.concat(client.Lines,"\n").."\n")
        client.Lines=nil
        launch["Client"..role]=client
    end
    local journal={}
    for _,row in ipairs(x.AuthorityCapture) do table.insert(journal,encode(p,row)) end
    files.Authority=save(work,leg.."-Authority.log",table.concat(journal,"\n").."\n")
    files.Worker=write_worker(p,work,leg,x.WorkerStreams[1],s)
    launch.Worker=h.clone(x.WorkerStreams[1])
    launch.Worker.rows=nil
    for _,role in ipairs({"Authority","Worker","A","B"}) do
        local digest=files[role].sha
        m.Originals[role],r.Originals[role],launch.Origins[role].Sha256=digest,digest,digest
    end
    if s.operation=="reject-missing-terminal-status" then launch.Launcher.TerminalComplete=nil end
    if s.operation=="reject-wrong-independent-callback" then r.HostInputCollected.Sequences[1]=s.sequence end
    for name,obj in pairs({Launch=launch,Manifest=m,References=r}) do
        files[name]=save(work,leg.."-"..name..".json",encode(p,obj))
    end
    return files
end

local function reconstruct(p,files,leg)
    for _,role in ipairs({"Manifest","References","Launch","Authority","Worker","A","B"}) do
        local f=files[role]
        if not f or not os.isfile(f.file) or #f.sha~=64 or not f.sha:match("^[0-9A-F]+$") then
            return nil,leg.." missing closed "..role.." file or independent SHA256"
        end
    end
    local m= document(p,files.Manifest)
    local refs= document(p,files.References)
    local x= document(p,files.Launch)
    local raw={}
    for _,role in ipairs({"Authority","Worker","A","B"}) do
        local origin=x.Origins[role]
        assert(origin.Complete==true and origin.Dropped==0,"unclosed original capture")
        if origin.Sha256~=files[role].sha or m.Originals[role]~=origin.Sha256 or refs.Originals[role]~=origin.Sha256 then
            return nil,leg.." "..role.." original pin mismatch"
        end
        local data,why=lines(p,files[role],role)
        if not data then return nil,why end
        raw[role]=data
    end
    x.Leg,x.EligibilityByTarget=leg,{}
    assert(#x.Offers==5,"requires five reviewed offers")
    for i,v in ipairs(x.Offers) do
        local tick=m.Anchor+i-1
        assert(p.common.matches(v,{Action="right",QASourceTick=tick,LastOfferConfirmedTick=tick,
            EligibleTick=tick-4,TargetTick=tick+12}),"offer timeline mismatch")
        x.EligibilityByTarget[p.common.decimal(v.TargetTick)]=v.EligibleTick
    end
    x.ClientA.Lines,x.ClientB.Lines,x.AuthorityCapture=raw.A,raw.B,raw.Authority
    local completed,why=worker_rows(p.common,x.Worker,raw.Worker)
    if not completed then return nil,why end
    x.Worker.rows=completed
    x.WorkerStreams={x.Worker}
    local streams,reason=p.pair.leg(p,x,m,refs,leg)
    if not streams then return nil,reason end
    return {bundle=x,streams=streams,refs=refs}
end

-- Feed the same synthetic records through the live readers, with a matching
-- digest for each variant so only the original line ending can cause refusal.
local function check_framing(p,root,files,work)
    local opt={rootdir=path.join(root,"tools/pipeline/domains/gameplay"),anonymous=true}
    local reader=import("trial.evidence",opt)
    local workers=import("session.workers",opt)
    local context={common=p.common,data=p.data,json=p.json,bytes=import("core.base.bytes",{anonymous=true})}
    reader.init(context)
    local function read(file,role)
        return reader.lines(context,{Path=file.file,Sha256=file.sha},role)
    end
    local function observations(file)
        return workers.observation_rows({logs=work,data=p.data,files={}},path.filename(file.file))
    end
    local function expect_refusal(action,reason)
        local refusal
        try {
            action,
            catch {function(err) refusal=tostring(err) end}
        }
        assert(refusal and refusal:find(reason,1,true),"expected refusal for "..reason)
    end
    for _,role in ipairs({"Authority","Worker"}) do
        local complete,partial
        if role=="Worker" then
            partial=files.Worker
            complete=save(work,"complete-Worker.log",bytes(partial.file).."\n")
            local observed=observations(complete)
            assert(observed[#observed].kind=="worker_footer","missing complete observation footer")
            expect_refusal(function() observations(partial) end,"Incomplete observation log line")
        else
            complete=files.Authority
            partial=save(work,"partial-Authority.log",bytes(complete.file):sub(1,-2))
        end
        local rows=read(complete,role)
        assert(rows[#rows].kind==(role=="Worker" and "worker_footer" or "end"),"missing complete "..role.." footer")
        expect_refusal(function() read(partial,role) end,"incomplete "..role:lower().." log line")
        local accepted,reason=lines(p,partial,role)
        assert(not accepted and reason=="Incomplete observation log line","fixture accepted partial "..role)
    end
    for _,role in ipairs({"A","B"}) do
        local text=bytes(files[role].file):sub(1,-2)
        local file=save(work,"no-lf-"..role..".log",text)
        local rows=read(file,role)
        local fixture=assert(lines(p,file,role))
        assert(table.concat(rows,"\n")==text and p.common.equal(rows,fixture),"lost final client line for "..role)
    end
end

local function source_case(p,docs,s,work,root)
    local op,leg,h=s.operation,s.leg,p.common
    local files=expand(p,docs,leg,s,work)
    if op=="worker-unterminated-footer" then check_framing(p,root,files,work) end
    if s.substitute then
        local dest,other,source=s.substitute[1],s.substitute[2],s.substitute[3]
        assert((dest=="A" or dest=="B" or dest=="References") and
            (other=="zero" or other=="impaired"),"invalid source substitution")
        local inputs=leg==other and files or expand(p,docs,other,s,work)
        files[dest]=inputs[source]
    elseif op=="reject-missing-authority" then files.Authority=nil
    elseif op=="reject-missing-launch-descriptor" then files.Launch=nil end
    if op=="refuse-missing-selected-host-finish" then
        local other=expand(p,docs,"impaired",s,work)
        assert(files and other,"require both closed legs")
    end
    local part,why=reconstruct(p,files,leg)
    if not part then return why end
    local x,streams=part.bundle,part.streams
    if op=="refuse-missing-selected-host-finish" then
        local result=p.finish.witness(h,x.AuthorityCapture,leg,s.anchor)
        if result=="unavailable" and #h.filter(x.AuthorityCapture,"kind","gameplayTrialEnd")==0 then
            return leg.." unavailable: Missing selected Host finish"
        end
        return result
    end
    if op:sub(1,11)=="setup-take-" then
        local a=x.ClientA
        if op=="setup-take-missing-outcome" then a.Lines[3]=""
        elseif op=="setup-take-missing-confirmation" then a.Lines[1]=""
        elseif op=="setup-take-refused" then a.Lines[3]=a.Lines[3]:gsub("refusal=None","refusal="..s.refusal)
        elseif op=="setup-take-nonzero-request" then
            local changed
            a.Lines[3],changed=a.Lines[3]:gsub("request_id=0 ","request_id=21 ")
            assert(changed==1,"setup Take fixture lacks its zero request ID")
        elseif op=="setup-take-movement-zero-request" then
            local changed=0
            for i,line in ipairs(a.Lines) do
                if line:match("^client_outcome .- sequence=2 ") then
                    local n
                    a.Lines[i],n=line:gsub("request_id=%d+ ","request_id=0 ")
                    changed=changed+n
                end
            end
            assert(changed==1,"trial fixture lacks its first movement outcome")
        else raise("unknown setup mutation") end
        return p.projection.setup(h,a,s.anchor,h.policy(leg))
    end
    if op=="applied-motion-uses-selected-callback" or op=="reject-repeated-applied-request" then
        local effects=streams.AppliedMotion
        if s.replace then
            local from,to=s.replace[1],s.replace[2]
            effects[to]=h.clone(effects[from],{sequence=effects[to].sequence})
            x.AuthorityCapture[effects[to].sequence+1]=effects[to]
        else assert(#effects==s.count,"incorrect number of applied effects") end
        return p.pair.motion(h,x,streams,part.refs)
    end
    if op=="complete-host-and-recipient-coverage" then
        for _,key in ipairs({"Authority","ViewsA","ViewsB"}) do
            assert(#streams[key]==s.samples,"missing samples for "..key)
        end
        return "pass"
    end
    if op=="worker-original-bytes-and-completions" then
        assert(#x.Worker.rows==s.completions and h.equal(x.Worker.rows,docs[leg].WorkerStreams[1].rows) and
            hash.sha256(files.Worker.file):upper()==files.Worker.sha,"changed worker bytes or completions")
        return "pass"
    end
    return "unexpected source acceptance"
end

local function terminal_pair(p,docs,s,work)
    local h,x,m,refs=p.common,docs.impaired,docs.Manifest.impaired,docs.References.impaired
    local old,byTick,rows,map={},{},{},{}
    for _,r in ipairs(x.AuthorityCapture) do
        if r.eventKind=="queueDisposition" then
            assert(not old[r.releaseOrdinal],"duplicate original terminal")
            old[r.releaseOrdinal]=r
        end
    end
    assert(h.count(old)==6 and #s.ticks==6 and #s.order==6 and s.target==2,"incomplete disposition plan")
    for i,t in ipairs(s.ticks) do byTick[t]=s.order[i] end
    for _,r in ipairs(x.AuthorityCapture) do
        if r.eventKind~="queueDisposition" then
            table.insert(rows,r)
            local id=r.kind=="laneCommit" and byTick[r.tick]
            if id and not (s.operation=="terminal-absent" and id==s.target) then
                local terminal=old[id]
                if s.operation=="terminal-duplicate" and id==4 then
                    terminal=h.clone(old[s.target],{sequence=terminal.sequence})
                end
                terminal.dispositionTick=r.tick
                if s.operation=="terminal-wrong-release" and id==s.target then
                    terminal.occurrenceRef=terminal.occurrenceRef+1
                end
                table.insert(rows,terminal)
            end
        end
    end
    for i=2,#rows-1 do
        map[rows[i].sequence]=i-1
        rows[i].sequence=i-1
    end
    for _,row in ipairs(rows) do
        for _,field in ipairs({"callbackRef","collectedRef","commitRef"}) do
            if row[field] then row[field]=map[row[field]] end
        end
    end
    local function remap(seqs)
        local result=p.json.mark_as_array({})
        for _,seq in ipairs(seqs) do if map[seq] then table.insert(result,map[seq]) end end
        return result
    end
    x.CallbackInventory=remap(x.CallbackInventory)
    for _,ref in pairs(refs) do
        if ref.Process==x.Identity.Host and ref.Sequences then ref.Sequences=remap(ref.Sequences) end
    end
    local links={}
    for key,seq in pairs(refs.Collected.CallbackLinks) do links[h.decimal(map[tonumber(key)])]=map[seq] end
    refs.Collected.CallbackLinks=links
    if s.operation=="terminal-missing-own-collect" then
        local collected=h.filter(h.filter(rows,"eventKind","collected"),"releaseOrdinal",s.target)[1]
        local native=rows[collected.callbackRef+1]
        assert(native.kind=="host_input_collected","missing original Collect")
        native.kind="absentSyntheticCallback"
    end
    rows[#rows].written,rows[#rows].attempted=#rows-2,#rows-2
    x.AuthorityCapture=rows
    local digest=save(work,"authority.json",encode(p,rows)).sha
    x.Origins.Authority.Sha256,m.Originals.Authority,refs.Originals.Authority=digest,digest,digest
    for _,key in ipairs({"Manifest","References","impaired"}) do
        local file=save(work,key..".json",encode(p,docs[key]))
        docs[key]=document(p,file)
    end
end

function run(p,root,s,work)
    if s.lines then
        local r=p.ledger.read(s.lines)
        if not r then return "unavailable" end
        assert(#r.rows==1 and not r.accounted and p.common.equal(s.lineage,{source=r.rows[1].line,
            terminal=r.line,occurrence=r.rows[1].occurrenceRef,losses=r.losses}),"local occurrence lineage differs")
        return "pass"
    end
    local docs=load_pair(p,root)
    if s.family=="sources" then return source_case(p,docs,s,work,root) end
    if s.family=="terminal" then terminal_pair(p,docs,s,work) end
    local status,result=p.pair.compare(p,docs,s)
    if result then save(work,"paired-comparison.json",encode(p,{scope="offline-synthetic",legs=result})) end
    return status
end
