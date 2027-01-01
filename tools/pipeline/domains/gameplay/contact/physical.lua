-- Compare the public begin/exit/begin vector for both retained and fixture inputs.
local json = import("core.base.json", {anonymous=true})
local ids=import("identity",{rootdir=path.join(os.scriptdir(),"../session"),anonymous=true})
local function present(x)
    return type(x)=="string" and x:find("%S") ~= nil
end

local function witness()
    local poses = {[60]=-90,[61]=-80,[62]=-70,[63]=-60,[80]=-70,[81]=-80,[82]=-90,
                   [100]=-80,[101]=-70,[102]=-60,[103]=-50}
    local x, rows, cues = -100, {}, {}
    for i=59,110 do
        x = poses[i] or x
        local edge = (i==63 or i==102) and "begin" or (i==82 and "exit" or "none")
        rows[#rows+1]={Tick=300+i,BodyId="fixture",Owner="A:1",Xmm=x,Ymm=0,Zmm=0,
            Hits=i>=102 and 2 or (i>=63 and 1 or 0),Inside=(i>=63 and i<=81) or i>=102,
            Edge=edge,EdgeRef="edge-"..i}
    end
    for i, role in ipairs({"Host","A:1","B:1"}) do
        cues[i]={Role=role,Id="new-cue",BodyId="fixture",BeginRef="edge-102",CommittedTick=403,SourceRef="cue-"..role}
    end
    return {SchemaVersion=1,AnchorTick=300,BodyId="fixture",Authority=rows,Cues=cues,
        Evidence={DeniedReadRef="denial-source",RestoredReadRef="restoration-source",CueCoverageRef="complete-streams",
                  DeniedBeginRef="edge-63",RestoredBeginRef="edge-102"}}
end

local function compare_authority(v, w)
    local i, begins = 0, {}
    for _, span in ipairs(v.physical) do
        for t=math.floor(span[1]),math.floor(span[2]) do
            i=i+1
            local a=w.Authority[i]
            if not a then return "Missing authority tick +"..t end
            if a.Tick~=w.AnchorTick+t or a.BodyId~=w.BodyId or a.Owner~="A:1" or a.Xmm~=span[3]
                or a.Ymm~=0 or a.Zmm~=0 or a.Hits~=span[4] or a.Inside~=span[5] or a.Edge~=span[6] then
                return "Physical mismatch at +"..t
            end
            if a.Edge=="begin" then
                if not present(a.EdgeRef) then return "Missing begin reference at +"..t end
                begins[t]=a.EdgeRef
            end
        end
    end
    if #w.Authority~=i then return "Extra authority rows" end
    return nil,i,begins
end

local function compare(v, w)
    local mismatch,i,begins=compare_authority(v,w)
    if mismatch then return mismatch end
    local e=w.Evidence
    for _, k in ipairs({"DeniedReadRef","RestoredReadRef","CueCoverageRef"}) do
        if not present(e[k]) then return "Missing external "..k end
    end
    if begins[63]==begins[102] or e.DeniedReadRef==e.RestoredReadRef or e.DeniedBeginRef~=begins[63]
        or e.RestoredBeginRef~=begins[102] then return "External verdicts do not bind distinct begins" end
    if #w.Cues~=3 then return "Expected one commit and two confirmed deliveries" end
    local seen={}
    for j, role in ipairs({"Host","A:1","B:1"}) do
        local c=w.Cues[j]
        if c.Role~=role or c.BodyId~=w.BodyId or c.CommittedTick~=w.AnchorTick+103 or c.BeginRef~=begins[102]
            or not present(c.Id) or c.Id~=w.Cues[1].Id or not present(c.SourceRef) or seen[c.SourceRef] then
            return "Restored cue mismatch at "..role
        end
        seen[c.SourceRef]=true
    end
    return nil,{authority=i,cue=w.Cues[1].Id,schema=w.SchemaVersion}
end

local function publication_precedes_lane(publication, lane)
    return publication.sequence < lane.sequence
end

function matches_original_line(observation, original_line)
    return observation.line == original_line
end

-- Journal and recipients have already passed the original public stream readers.
-- Filter only the lane window. Replay, extra cues and extra recipients anywhere
-- in the closed encounter must still be visible to the cardinality checks.
function native(data,v,plan,f,j,clients)
    local b,e=f.Binding,f.Evidence
    local body,t=ids.decimal(b.BodyId),plan.AnchorTick
    local first,last=plan.FirstAuthorityTick,plan.FinalAuthorityTick
    assert(b.Role=="A:1" and b.Player==b.Roles.A.Player and b.AnchorTick==t and body~="0" and
        e.BodyId==b.BodyId and e.AnchorTick==t and e.HostObservationRef==plan.HostObservationRef and
        e.RunId==plan.RunId and e.Run==b.Run and e.Session==b.Session and e.HostProcess==b.HostProcess and
        j.footer.lastTick>=last,"wrong or incomplete ContactDenial episode")
    local authority,publications,ack={},{}
    local x=-100
    for _,r in ipairs(j.rows) do
        if r.kind=="laneCommit" and r.tick>=first and r.tick<=last then
            local s=r.snapshot
            assert(r.tick==first+#authority and r.snapshotStatus=="observed" and data.is_object(s) and
                s.bodyId==b.BodyId and s.owner==b.Player and data.is_array(s.positionMm) and #s.positionMm==3 and
                r.beforeXMm==x and r.afterXMm==s.positionMm[1] and r.contacts==s.contacts and
                type(r.began)=="boolean" and type(r.ended)=="boolean" and type(r.overlapping)=="boolean" and
                not (r.began and r.ended),"incomplete or inconsistent contact lane")
            x=r.afterXMm
            authority[#authority+1]={Tick=r.tick,BodyId=body,Owner=b.Role,Xmm=x,Ymm=s.positionMm[2],
                Zmm=s.positionMm[3],Hits=s.contacts,Inside=r.overlapping,EdgeRef="authority:"..r.sequence,
                Edge=r.began and "begin" or (r.ended and "exit" or "none")}
        elseif r.kind=="validatedWorkerReply" then
            assert(r.contact~=nil,"missing native contact field")
            if r.contact~=json.purenull then
                assert(not ack and data.is_object(r.contact),"extra or malformed contact acknowledgement")
                ack=r
            end
        elseif r.kind=="publishCue" then
            publications[#publications+1]=r
        end
    end
    assert(#authority==52 and #j.cues==1 and ack and #publications==2,"incomplete or replayed contact episode")
    local cue,begin,commit=j.cues[1],j.commits[t+102],j.commits[t+103]
    assert(begin.began and ack.contactAck==true and ack.tick==t+103 and cue.tick==ack.tick and
        ack.contact.beginTick==begin.tick and ack.contact.bodyId==b.BodyId and ack.contact.cueId==cue.id and
        begin.sequence<ack.sequence and ack.sequence<cue.sequence,"wrong restored contact occurrence")
    local cues,deliveries={},{}
    local function add(who,source)
        cues[#cues+1]={Role=who,Id=ids.decimal(cue.id),BodyId=body,CommittedTick=cue.tick,
            BeginRef="authority:"..begin.sequence,SourceRef=source}
    end
    add("Host","authority:"..cue.sequence)
    for _,role in ipairs({"A","B"}) do
        local client,who,lines=clients[role],b.Roles[role],e.OriginalLines[role]
        local publication
        for _,p in ipairs(publications) do
            if p.peer==who.Peer and p.epoch==who.Epoch then
                assert(not publication,"duplicate contact publication")
                publication=p
            end
        end
        assert(publication and publication.id==cue.id and publication.tick==cue.tick and
            cue.sequence<publication.sequence and publication_precedes_lane(publication,commit),
            "missing publication before restored lane commit")
        local delivery=client.cues[1]
        assert(#client.cues==1 and delivery.id==cue.id and delivery.tick==cue.tick and
            delivery.deliveredThrough>=cue.tick and delivery.deliveredThrough<=last and
            matches_original_line(delivery,lines.CueLine) and delivery.line>lines.BaselineLine,"wrong original cue delivery")
        local through=0
        for tick,snapshot in pairs(client.snapshots) do
            assert(snapshot.bodyId==b.BodyId and snapshot.epoch==who.Epoch,"foreign recipient snapshot")
            through=math.max(through,tick)
        end
        assert(through>=last,"recipient stopped before final contact sample")
        deliveries[role]={Line=delivery.line,DeliveredThrough=delivery.deliveredThrough,PublishSequence=publication.sequence}
        add(role..":1",role..":1:"..ids.decimal(who.Process)..":"..delivery.line)
    end
    local reason=compare(v,{AnchorTick=t,BodyId=body,Authority=authority,Evidence=e,Cues=cues})
    assert(not reason,reason)
    return {Authority=authority,Cues=cues,ContactSequence=ack.sequence,Deliveries=deliveries,
        GuestVerdict="Missing-Daybreak"}
end

-- Detect duplicate names in the serialized object before a JSON decoder can collapse them.
local function roundtrip(w, duplicate)
    local raw = json.encode(w)
    if duplicate then raw='{"'..duplicate..'":1,'..raw:sub(2) end
    if #raw>65536 then return nil,"Contact denial witness exceeds size bound" end
    local levels, i = {},1
    while i<=#raw do
        local ch=raw:sub(i,i)
        if ch=='{' then levels[#levels+1]={}
        elseif ch=='}' then table.remove(levels)
        elseif ch=='"' then
            local start=i
            i=i+1
            while i<=#raw and raw:sub(i,i)~='"' do
                if raw:sub(i,i)=='\\' then i=i+1 end
                i=i+1
            end
            if raw:sub(i+1):find("^%s*:") then
                local key=raw:sub(start+1,i-1)
                local fields=levels[#levels]
                if fields[key] then return nil,"Unexpected or duplicate witness field" end
                fields[key]=true
            end
        end
        i=i+1
    end
    return json.decode(raw)
end

local function sample(short)
    local raw=witness()
    local h={kind="authorityCapture",schemaVersion=1,runId=81,sessionId=82,process=9}
    local b={Run=81,Session=82,HostProcess=9,BodyId=17,AnchorTick=1000,Role="A:1",Player=71,Roles={}}
    local rows,clients,lines={}, {}, {}
    local function add(row)
        rows[#rows+1]=row
        row.sequence=#rows
    end
    local x=-100
    for _, r in ipairs(raw.Authority) do
        r.Tick,r.BodyId=r.Tick+700,"17"
        local tick=r.Tick
        if tick==1103 then
            add({kind="validatedWorkerReply",tick=tick,contactAck=true,contact={cueId=51,beginTick=1102,bodyId=17}})
            add({kind="committedCue",tick=tick,id=51})
            for j=1,2 do add({kind="publishCue",tick=tick,id=51,peer=20+j,epoch=j}) end
        end
        if not short or r.Edge=="begin" or tick==1103 then
            add({kind="laneCommit",tick=tick,began=r.Edge=="begin",ended=r.Edge=="exit",overlapping=r.Inside,
                 snapshotStatus="observed",beforeXMm=x,afterXMm=r.Xmm,contacts=r.Hits,
                 snapshot={bodyId=17,owner=71,positionMm={r.Xmm,0,0},contacts=r.Hits}})
            r.EdgeRef="authority:"..#rows
        end
        x=r.Xmm
    end
    if not short then add({kind="hostStop",tick=1110,appExitCode=0}) end
    for i,role in ipairs({"A","B"}) do
        b.Roles[role]={Role=role,Attempt=1,Process=10+i,Peer=20+i,Player=70+i,Epoch=i,BaselineTick=690}
        clients[role]={Header={kind="capture",schemaVersion=1,role="client",process=10+i,runId=81,sessionId=82},Rows={
            {kind="client_observation",epoch=i,line=2,tick=690,bodyId="17",baseline=true},
            {kind="client_observation",epoch=i,line=8,tick=1103,bodyId="17",baseline=false},
            {kind="client_cue",epoch=i,line=9,tick=1103,id="51"},
            {kind="client_observation",epoch=i,line=10,tick=1110,bodyId="17",baseline=false}}}
        lines[role]={Process=10+i,Epoch=i,SourceRef="synthetic-"..role.."-lines",BaselineLine=2,CueLine=9}
    end
    return {Binding=b,Journal={Header=h,Rows=rows,Footer={kind="end",complete=true,stopComplete=true,attempted=57,
        written=57,droppedRecords=0,incompleteTicks=0,workerTelemetryDrops=0,lastTick=1110}},
        Authority=raw.Authority,Clients=clients,OriginalLines=lines}
end

function fixture(m, mode, expect)
    if mode=="witness" or mode=="witness-json" then return witness() end
    local f=sample(mode=="cue")
    if mode=="cue" or mode=="physical" then return f end
    f.Anchor={RunId="synthetic-81",HostObservationRef="synthetic-host",ObservedTick=690,AnchorTick=1000}
    f.Baselines={}
    for i,role in ipairs({"A","B"}) do
        local t=i==1 and 695 or 1024
        f.Binding.Roles[role].BaselineTick=t
        f.Clients[role].Rows[1].tick=t
        f.OriginalLines[role].BaselineRef="synthetic-"..role
        f.Baselines[i]={Participant=role..":1",RunId=f.Anchor.RunId,Original=true,Eligible=true,Tick=t,BodyId="17",
                        SourceRef="synthetic-"..role,Process=10+i,Epoch=i,Line=2}
    end
    f.Scripts={{Participant="A:1",Sha256=m.v.scriptSha256,Bytes=m.v.script}}
    f.Evidence={RunId="synthetic-81",HostObservationRef="synthetic-host",Run=81,Session=82,HostProcess=9,AnchorTick=1000,
        BodyId=17,DeniedReadRef="synthetic-denial",RestoredReadRef="synthetic-restoration",DeniedBeginRef="authority:5",
        RestoredBeginRef="authority:44",CueCoverageRef="synthetic-coverage",BaselineOrderRef="synthetic-before-offer",
        OriginalLines=f.OriginalLines,CausalOrder={RunId="synthetic-81",SourceRef="synthetic-before-offer",
            ABaselineRef="synthetic-A",BBaselineRef="synthetic-B",OfferRef="synthetic-first-A-offer",
            OfferParticipant="A:1",OfferProcess=11,OfferTick=1024,OfferTarget=1030,OfferAction="take",
            ScriptSha256=m.v.scriptSha256,ABaselineOrdinal=1,BBaselineOrdinal=2,OfferOrdinal=3}}
    if expect.swap then
        local rows=f.Journal.Rows
        rows[47],rows[48]=rows[48],rows[47]
        rows[47].sequence,rows[48].sequence=47,48
    end
    return f
end

local function project(f)
    local foot, rows=f.Journal.Footer,f.Journal.Rows
    if not foot or foot.kind~="end" or not foot.complete or not foot.stopComplete or foot.written~=#rows
        or foot.attempted~=#rows or foot.droppedRecords~=0 or foot.incompleteTicks~=0 or foot.workerTelemetryDrops~=0
        or foot.lastTick~=1110 then return "Contact authority journal is not complete" end
    local stop=rows[#rows]
    if stop.kind~="hostStop" or stop.tick~=1110 or stop.appExitCode~=0 then return "Contact authority terminal Host row differs" end
    local out,x={},-100
    for i,r in ipairs(rows) do
        if r.kind=="laneCommit" then
            local snap=r.snapshot
            if r.tick~=1059+#out or r.snapshotStatus~="observed" or not snap or snap.bodyId~=17 or snap.owner~=71
                or r.beforeXMm~=x or snap.positionMm[1]~=r.afterXMm or r.contacts~=snap.contacts
                or (r.began and r.ended) then return "Contact lane differs" end
            x=r.afterXMm
            out[#out+1]={Tick=r.tick,BodyId="17",Owner=f.Binding.Role,Xmm=x,Ymm=snap.positionMm[2],Zmm=snap.positionMm[3],
                Hits=snap.contacts,Inside=r.overlapping,Edge=r.began and "begin" or (r.ended and "exit" or "none"),
                EdgeRef="authority:"..i}
        end
    end
    if #out~=52 then return "Contact lane window incomplete" end
    f.Authority=out
end

local function cues(f)
    local b,h=f.Binding,f.Journal.Header
    if b.AnchorTick~=1000 or b.BodyId~=17 or b.Role~="A:1" or b.Player~=b.Roles.A.Player then return "Wrong episode" end
    if h.kind~="authorityCapture" or h.schemaVersion~=1 or h.runId~=b.Run or h.sessionId~=b.Session
        or h.process~=b.HostProcess then return "Foreign Host" end
    local lane, commits, replies, pub={}, {}, {}, {}
    for i,r in ipairs(f.Journal.Rows) do
        if r.sequence~=i then return "Host order" end
        if r.kind=="laneCommit" then
            if lane[r.tick] then return "Expected one begin" end
            lane[r.tick]=r
        elseif r.kind=="committedCue" then commits[#commits+1]=r
        elseif r.kind=="validatedWorkerReply" and r.contact then replies[#replies+1]=r
        elseif r.kind=="publishCue" then pub[#pub+1]=r end
    end
    if #f.Authority~=52 then return "Missing physical projection" end
    for _,offset in ipairs({63,102}) do
        local a, native=f.Authority[offset-58],lane[1000+offset]
        if not native or native.began~=true or native.snapshot.bodyId~=17 or a.Edge~="begin"
            or a.Tick~=native.tick or a.BodyId~="17" or a.EdgeRef~="authority:"..native.sequence then
            return "Wrong physical attribution"
        end
    end
    if not lane[1103] then return "Expected one restored cue lane" end
    if #commits~=1 then return "Expected one Host cue" end
    if type(commits[1].id)~="number" then return "Invalid cue integer" end
    if #replies~=1 then return "Expected one Host contact" end
    local ack,c=replies[1],commits[1]
    if c.tick~=1103 or ack.tick~=1103 or ack.contact.bodyId~=17 or ack.contact.beginTick~=1102
        or ack.contact.cueId~=c.id or ack.contactAck~=true or lane[1102].sequence>=ack.sequence
        or ack.sequence>=c.sequence then return "Wrong restored event" end
    if #pub~=2 then return "Expected two publications" end
    for _,key in ipairs({"Process","Peer","Epoch","Player"}) do
        if b.Roles.A[key]==b.Roles.B[key] then return "Aliased originals" end
    end
    local result={authority=#f.Authority,contact=ack.sequence,publish={},commit=c.sequence,begin=lane[1102].sequence,
                  guest="Missing-Daybreak",cues={}}
    local function cue(role,source)
        table.insert(result.cues,{Role=role,Id=tostring(c.id),BodyId="17",BeginRef=f.Authority[44].EdgeRef,
                                CommittedTick=c.tick,SourceRef=source})
    end
    cue("Host","authority:"..c.sequence)
    for i,role in ipairs({"A","B"}) do
        local client,who,original=f.Clients[role],b.Roles[role],f.OriginalLines[role]
        local head=client.Header
        if who.Role~=role or who.Attempt~=1 or who.Process==h.process or head.kind~="capture" or head.role~="client"
            or head.schemaVersion~=1 or head.runId~=b.Run or head.sessionId~=b.Session or head.process~=who.Process then
            return "Wrong original recipient"
        end
        local found={}
        for _,p in ipairs(pub) do
            if p.peer==who.Peer and p.epoch==who.Epoch then found[#found+1]=p end
        end
        if #found~=1 then return "Expected one recipient publication" end
        local p=found[1]
        if p.id~=c.id or p.tick~=1103 or p.sequence<=c.sequence then return "Wrong publication" end
        if not publication_precedes_lane(p,lane[1103]) then
            return "Restored cue publication does not precede the +103 lane commit"
        end
        if not present(original.SourceRef) or original.Process~=who.Process or original.Epoch~=who.Epoch
            or original.BaselineLine<1 or original.CueLine<=original.BaselineLine then return "Missing independent original lines for "..role end
        local line,through,delivery=0,0,nil
        for _,r in ipairs(client.Rows) do
            if r.line<=line or r.epoch~=who.Epoch then return "Recipient order or epoch" end
            line=r.line
            if r.kind=="client_observation" then
                if r.bodyId~="17" or r.baseline~=(through==0) or r.tick<=through or
                    (r.baseline and (r.tick~=who.BaselineTick or r.tick>1024)) then return "Wrong confirmation" end
                if r.baseline and not matches_original_line(r,original.BaselineLine) then
                    return "Original baseline line differs for "..role
                end
                through=r.tick
            elseif r.kind=="client_cue" then
                if delivery then return "Duplicate delivery" end
                if r.id~=tostring(c.id) or r.tick~=1103 then return "Wrong delivery" end
                if through<1103 or through>1110 then return "Outside confirmation window" end
                if not matches_original_line(r,original.CueLine) then return "Original cue line differs for "..role end
                delivery=line
            else return "Unexpected recipient row" end
        end
        if not delivery or through<1110 then return "Incomplete delivery" end
        result.publish[i]=p.sequence
        cue(role..":1",role..":1:"..who.Process..":"..delivery)
    end
    return nil,result
end

local function ordinals(f)
    local e=f.Evidence
    local order=e.CausalOrder
    if not order then return "Missing independent first-offer causal evidence." end
    if order.SourceRef~=e.BaselineOrderRef then return "First-offer causal source differs." end
    if order.RunId~=f.Anchor.RunId or order.ABaselineRef~=f.Baselines[1].SourceRef or order.BBaselineRef~=f.Baselines[2].SourceRef
        or order.OfferParticipant~="A:1" or order.OfferProcess~=f.Baselines[1].Process or order.OfferTick~=1024
        or order.OfferTarget~=1030 or order.OfferAction~="take" or order.ScriptSha256~=f.Scripts[1].Sha256 then
        return "Missing bound first-offer causal evidence."
    end
    local a,b,t=order.ABaselineOrdinal,order.BBaselineOrdinal,order.OfferOrdinal
    if not a or not b or not t or a<1 or b<1 or a==b or a>=t or b>=t then
        return "Both original baselines must be recorded before the first offer."
    end
end

function review(m, f, mode, expect)
    if mode=="witness-json" then
        local w,reason=roundtrip(f,expect.duplicate)
        if reason then return reason end
        return compare(m.v,w)
    elseif mode=="witness" then return compare(m.v,f)
    elseif mode=="cue" then
        local reason,out=cues(f)
        if reason then return reason end
        local roles={"Host","A:1","B:1"}
        local sources={"authority:4","A:1:11:9","B:1:12:9"}
        if #out.cues~=3 or out.evidence then return "Wrong result scope" end
        for i,c in ipairs(out.cues) do
            local count=0
            for _ in pairs(c) do count=count+1 end
            if count~=6 or c.Role~=roles[i] or c.SourceRef~=sources[i] or c.Id~="51" or c.CommittedTick~=1103
                or c.BeginRef~="authority:2" or c.BodyId~="17" then return "Wrong cue fields" end
        end
        return nil,out
    end
    if mode~="physical" then
        local b,e=f.Binding,f.Evidence
        if not e then return "Missing independent contact encounter evidence." end
        if mode=="numeric" then
            local refusal=ordinals(f)
            if refusal then return refusal end
        end
        for _,key in ipairs({"RunId","HostObservationRef","DeniedReadRef","RestoredReadRef","DeniedBeginRef",
                             "RestoredBeginRef","CueCoverageRef","BaselineOrderRef"}) do
            if not present(e[key]) then return "Missing independent contact encounter evidence: "..key end
        end
        for _,key in ipairs({"Run","Session","HostProcess","AnchorTick","BodyId"}) do
            if e[key]~=b[key] then return "Contact encounter identity differs: "..key end
        end
        if b.AnchorTick~=f.Anchor.AnchorTick or e.RunId~=f.Anchor.RunId or e.HostObservationRef~=f.Anchor.HostObservationRef
            or f.Anchor.ObservedTick<1 or b.AnchorTick-f.Anchor.ObservedTick<m.v.minimumLead then return "Contact encounter anchor evidence differs." end
        if #f.Scripts~=1 or f.Scripts[1].Participant~="A:1" or f.Scripts[1].Bytes~=m.v.script
            or f.Scripts[1].Sha256~=m.v.scriptSha256 then return "Expected exactly one matching A:1 script and passive B:1." end
        for i,role in ipairs({"A","B"}) do
            local original,who,base=e.OriginalLines[role],b.Roles[role],f.Baselines[i]
            if original.BaselineRef~=base.SourceRef or original.BaselineLine~=base.Line then
                return "Independent baseline line binding differs: "..role
            end
            if who.Process~=base.Process or who.Epoch~=base.Epoch or who.BaselineTick~=base.Tick or base.BodyId~="17"
                or not base.Original or not base.Eligible or base.Tick>1024 or base.Participant~=role..":1" then
                return "Contact encounter baseline differs: "..role
            end
        end
    end
    local reason=project(f)
    if reason then return reason end
    local refusal,result=cues(f)
    if refusal then return refusal end
    if mode=="physical" then
        local mismatch=compare_authority(m.v,{AnchorTick=f.Binding.AnchorTick,BodyId="17",Authority=f.Authority})
        if mismatch then return mismatch end
        if f.Authority[5].EdgeRef~="authority:5" or result.cues[1].SourceRef~="authority:46"
            or f.Journal.Rows[49].kind~="laneCommit" or f.Journal.Rows[49].tick~=1103 then
            return "Physical/cue interop differs"
        end
        for _,cue in ipairs(result.cues) do
            if cue.BeginRef~="authority:44" then return "Physical/cue interop differs" end
        end
        return nil,result
    end
    local mismatch=compare(m.v,{AnchorTick=f.Anchor.AnchorTick,BodyId="17",Authority=f.Authority,Evidence=f.Evidence,Cues=result.cues})
    if mismatch then return mismatch end
    if result.cues[1].Id~="51" or #f.Baselines~=2 then return "Combined public projection differs" end
    result.evidence="OfflineNumericFixture"
    return nil,result
end
