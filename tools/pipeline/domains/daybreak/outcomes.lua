-- Pure joins over actual original live records. These constants are the predeclared ordinary case oracle.
local null=import("core.base.json",{anonymous=true}).purenull
local function value(v) return v~=nil and v~=null end
local function decimal_compare(a,b) return #a>#b or (#a==#b and a>b) end
local function canonical(value)
    assert(type(value)=="string" and value:match("^%d+$"),"malformed original public decimal")
    local digits=value:gsub("^0+","");if digits=="" then digits="0" end
    assert(#digits<=19 and (#digits<19 or digits<="9223372036854775807"),"original public decimal outside retained contract")
    return digits
end
local function schema(fields,names)
    local allowed={};for _,name in ipairs(names) do allowed[name]=true;assert(fields[name]~=nil,"missing original public field") end
    for name in pairs(fields) do assert(allowed[name],"unrelated original public field") end
    for _,name in ipairs(names) do
        if name~="action" and name~="refusal" then fields[name]=canonical(fields[name]) end
    end
end
local function read_public(file,complete)
    assert(type(file)=="string" and path.is_absolute(file) and not file:find("%z") and
        os.isfile(file) and not os.islink(file) and os.filesize(file)<=67108864,"original public log unavailable or oversized")
    for part in file:gmatch("[^/\\]+") do assert(part~="." and part~="..","nonordinary original public log component") end
    local current=file
    while current~=path.directory(current) do assert(not os.islink(current),"redirected original public log");current=path.directory(current) end
    local raw=io.readfile(file,{encoding="binary"});local rows={}
    assert(#(raw:match("([^\n]*)$") or "")<=65536,"oversized incomplete original public line")
    if complete then assert(raw=="" or raw:sub(-1)=="\n","incomplete closed original public log") end
    for line in raw:gmatch("([^\n]*)\n") do assert(#line<=65537,"oversized original public line");table.insert(rows,(line:gsub("\r$",""))) end
    return rows
end
function inputs(record,baseline,plan,obs,complete)
    assert((record.role=="A" or record.role=="B") and record.attempt==1 and record.baselineEpoch and
        baseline and baseline.process==record.identity and baseline.epoch==record.baselineEpoch and baseline.line>0 and
        baseline.originalRef==record.stdout..":"..baseline.line,"original input source is not its retained first baseline")
    local targets=record.role=="A" and {plan.AnchorTick+30,plan.AnchorTick+812,plan.AnchorTick+813,plan.AnchorTick+814,plan.AnchorTick+815,plan.AnchorTick+816} or {plan.AnchorTick+850}
    local offers,outcomes,requests,cues={}, {},{},{}
    local confirmed,confirmed_line
    for n,line in ipairs(read_public(record.stdout,complete)) do
        if line:match("^client_observation ") then
            local sample=assert(obs.client(line),"malformed original confirmation")
            assert(sample.epoch==record.baselineEpoch and (not sample.baseline or n==baseline.line) and
                (sample.baseline or (confirmed and sample.tick>confirmed.tick)),"original confirmation stream disagrees with first baseline")
            confirmed=sample;confirmed_line=n
        elseif line:match("^client_input ") then
            local f=obs.fields(line);schema(f,{"local_us","epoch","sequence","confirmed_tick","target_tick","action"});local sequence=tonumber(f.sequence);local sent=tonumber(f.confirmed_tick);local target=tonumber(f.target_tick)
            assert(f.epoch==record.baselineEpoch and sequence==#offers+1 and target==targets[sequence] and
                f.action==((record.role=="A" and sequence==1) and "take" or "right") and sent and
                sent>=target-6 and sent<target and confirmed and confirmed.tick==sent,"original offered input differs from authored script or lead")
            table.insert(offers,{sequence=sequence,action=f.action,target=target,sentTick=sent,offerLine=n,confirmationLine=confirmed_line,
                actualLeadTicks=target-sent,exactSix=sent==target-6,originalRef=record.stdout..":"..n,originalRaw=line})
        elseif line:match("^client_outcome ") then
            local f=obs.fields(line);schema(f,{"local_us","epoch","sequence","settled_through","tick","request_id","refusal"});local sequence=tonumber(f.sequence);local frontier=f.settled_through:gsub("^0+","")
            if frontier=="" then frontier="0" end
            assert(#frontier<=19 and (#frontier<19 or frontier<="9223372036854775807"),"original settlement frontier outside signed native contract")
            local offer=sequence and offers[sequence];local moves=offer and record.role=="A" and offer.action=="right"
            assert(f.epoch==record.baselineEpoch and offer and tonumber(f.tick)==offer.target and (decimal_compare(frontier,tostring(sequence)) or frontier==tostring(sequence)) and
                f.request_id and f.request_id:match("^%d+$") and
                f.refusal==(record.role=="B" and 'Some("NotOwner")' or "None") and
                (moves and f.request_id~="0" or not moves and f.request_id=="0"),"original settlement has no matching authored offer or refusal")
            local prior=outcomes[sequence]
            if prior then
                assert(prior.requestId==f.request_id and not decimal_compare(prior.frontier,frontier),"original repeated settlement contradicts its first occurrence")
                prior.frontier=frontier
            else
                if moves then assert(not requests[f.request_id],"native movement request reused");requests[f.request_id]=true end
                outcomes[sequence]={requestId=f.request_id,frontier=frontier,line=n,tick=offer.target,originalRef=record.stdout..":"..n,originalRaw=line}
            end
        elseif complete and line:match("^client_cue ") then
            local f=obs.fields(line);schema(f,{"local_us","epoch","tick","id"})
            assert(f.epoch==record.baselineEpoch and n>baseline.line and f.id and f.id:match("^[1-9]%d*$"),"original cue unbound")
            table.insert(cues,{id=f.id,tick=tonumber(f.tick),line=n,originalRef=record.stdout..":"..n,originalRaw=line})
        end
    end
    local exactSix=true
    for i=1,#targets do
        if not offers[i] or not outcomes[i] then assert(not complete,"original planned input/outcome missing");return end
        offers[i].requestId=outcomes[i].requestId;offers[i].outcomeLine=outcomes[i].line
        offers[i].outcomeRef=outcomes[i].originalRef;offers[i].outcomeRaw=outcomes[i].originalRaw
        if not offers[i].exactSix then exactSix=false end
    end
    assert(#offers==#targets,"extra original input offer")
    return {offers=offers,cues=cues,process=record.identity,epoch=record.baselineEpoch,exactSix=exactSix}
end
local function initial(plan,phases,records,obs,prefix)
    local base=assert(phases[prefix.."-a-baseline"]);local held=assert(phases[prefix.."-a-owned"]);local passive=assert(phases[prefix.."-b-baseline"])
    local a=assert(obs.admissions[records.A.baselineEpoch]);local b=assert(obs.admissions[records.B.baselineEpoch])
    local player=obs.decimal(a.player)
    assert(obs.decimal(a.player)~=obs.decimal(b.player) and held.owner==player and passive.owner==player and not base.owner and
        base.positionMm[1]==-100 and held.positionMm[1]==-100 and passive.positionMm[1]==-100 and
        base.contacts==0 and held.contacts==0 and passive.contacts==0 and base.tick<held.tick and
        passive.tick>=held.tick and passive.tick<=plan.AnchorTick+784 and base.bodyId==held.bodyId and held.bodyId==passive.bodyId,
        "original ordinary local roles do not share the observed owned body")
    for _,sample in ipairs({base,held,passive}) do
        local row=assert(obs.commits[sample.tick]);local s=row.snapshot
        local owner=value(s.owner) and obs.decimal(s.owner) or nil
        assert(obs.decimal(s.bodyId)==sample.bodyId and owner==sample.owner and obs.decimal(s.revision)==sample.revision and
            s.contacts==sample.contacts and #s.positionMm==3,"original local Host/client state differs")
        for i=1,3 do assert(s.positionMm[i]==sample.positionMm[i],"original local Host/client position differs") end
    end
    return held.bodyId,player
end
function verify(plan,phases,records,obs)
    assert(plan.Mode=="OfflineLocal" or plan.Mode=="LaneLimit","unrelated outcome collector")
    local anchor=plan.AnchorTick
    local body,owner=initial(plan,phases,records,obs,plan.Mode=="OfflineLocal" and "offline" or "lane")
    if plan.Mode=="LaneLimit" then
        for _,sample in ipairs(plan.Checkpoints) do
            assert(phases[sample.Id]==obs.commits[sample.Tick],"original lane phase lacks native occurrence")
            local row=obs.commits[sample.Tick]
            if sample.Action then
                assert(row.committedDirection==(sample.Action=="left" and -1 or 1) and value(row.requestId) and
                    row.beforeXMm==sample.Before and row.afterXMm==sample.After and row.snapshot.positionMm[1]==sample.After and
                    (sample.Before~=sample.After or row.began==false),"original lane boundary outcome differs")
            end
        end
        local x=-100;local requests={}
        for offset=184,3558 do
            local row=assert(obs.commits[anchor+offset],"original lane commit missing")
            local direction=(offset>=812 and offset<=1701 or offset==1710 or offset==3558) and -1 or
                ((offset==1720 or offset>=1740 and offset<=3538 or offset==3548) and 1 or nil)
            local after=direction and math.max(-9000,math.min(9000,x+10*direction)) or x
            assert(#row.snapshot.positionMm==3 and row.beforeXMm==x and row.afterXMm==after and row.snapshot.positionMm[1]==after and
                obs.decimal(row.snapshot.bodyId)==body and obs.decimal(row.snapshot.owner)==owner and
                (direction and row.committedDirection==direction and value(row.requestId) or
                not direction and not value(row.committedDirection) and not value(row.requestId)),"original lane trajectory or movement lineage differs")
            if direction then local request=obs.decimal(row.requestId);assert(not requests[request],"original lane request reused");requests[request]=true end
            x=after
        end
        return {status="original-lane-outcomes-retained",finalXmm=x}
    end
    assert(plan.Mode=="OfflineLocal","unrelated outcome collector")
    local a=assert(inputs(records.A,phases["offline-a-baseline"],plan,obs,true))
    local b=assert(inputs(records.B,phases["offline-b-baseline"],plan,obs,true))
    local x=-100;local revision;local accepted={};local request_ids={}
    local settled=anchor+856
    for tick=anchor+184,settled do
        local row=assert(obs.commits[tick],"original offline commit missing")
        local moving=tick>=anchor+812 and tick<=anchor+816
        local after=moving and x+10 or x
        local next_revision=obs.decimal(row.snapshot.revision)
        assert(obs.decimal(row.snapshot.bodyId)==body and obs.decimal(row.snapshot.owner)==owner and
            #row.snapshot.positionMm==3 and row.snapshot.positionMm[1]==after and row.beforeXMm==x and row.afterXMm==after and
            row.snapshot.contacts==(tick>=anchor+815 and 1 or 0) and row.began==(tick==anchor+815) and
            (moving and row.committedDirection==1 and value(row.requestId) or not moving and
                not value(row.requestId) and not value(row.committedDirection)),"original offline state or movement absence differs")
        if moving then
            local key=obs.decimal(row.requestId);local offer=a.offers[tick-(anchor+812)+2]
            assert(not request_ids[key] and offer.target==tick and offer.requestId==key and
                (not revision or decimal_compare(next_revision,revision)),"original A settlement does not match exact native movement")
            request_ids[key]=true;table.insert(accepted,{tick=tick,requestId=key,sequence=row.sequence})
        elseif revision then assert(next_revision==revision,"unoffered original offline revision changed") end
        x=after;revision=next_revision
    end
    local cue
    for _,row in pairs(obs.journal) do
        if row.kind=="committedCue" then assert(not cue and row.tick==anchor+816,"extra or mistimed original acknowledged cue");cue=row end
        if row.kind=="laneCommit" and row.tick>settled then
            assert(#row.snapshot.positionMm==3 and obs.decimal(row.snapshot.bodyId)==body and
                row.beforeXMm==x and row.afterXMm==x and row.snapshot.positionMm[1]==x and obs.decimal(row.snapshot.owner)==owner and
                obs.decimal(row.snapshot.revision)==revision and row.snapshot.contacts==1 and not value(row.requestId) and
                not value(row.committedDirection),"original late effect after registered settlement")
        end
    end
    assert(cue,"original acknowledged native cue absent")
    for _,record in ipairs({a,b}) do assert(#record.cues==1 and record.cues[1].id==obs.decimal(cue.id) and record.cues[1].tick==cue.tick,
        "original recipient cue differs from native acknowledgement") end
    return {status="original-offline-outcomes-retained",accepted=accepted,inputs={A=a,B=b,exactSix=a.exactSix and b.exactSix},cue=cue.originalRef,finalXmm=x}
end