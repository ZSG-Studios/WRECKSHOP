local function baseline_fixture(anchor)
    local b = {body=7,segment=anchor}
    for _,role in ipairs({"A","B"}) do
        local a = role == "A"
        local epoch,player,peer,pid = a and 4 or 5,a and 31 or 32,a and 91 or 92,a and 83 or 84
        local seq,tick = a and 1 or 3,anchor - (a and 810 or 50)
        local owner,revision,log = a and "None" or 31,a and 0 or 1,role .. ".log"
        b[role] = {
            tick=tick, baseline="true", position=-100, contacts=0, owner=owner, revision=revision,
            admission={kind="admittedPeer",sequence=seq,epoch=epoch,peer=peer,player=player,tick=tick-1},
            publication={kind="publishState",sequence=seq+1,epoch=epoch,peer=peer,tick=tick,
                state={bodyId=7,owner=owner,contacts=0,positionMm={-100,0,0},revision=revision}},
            record={role=role,attempt=1,identity=pid,log=log,baselineEpoch=epoch},
            header={kind="capture",schemaVersion=1,role="client",runId=171,sessionId=172,process=pid},
            phase={role=role,attempt=1,process=pid,log=log,line=2,tick=tick,epoch=epoch,
                   signal="supplemental-" .. role:lower() .. "-baseline"}
        }
    end
    return b
end

local function fields(s, expected, label)
    if type(s) ~= "table" then return "Missing " .. label end
    for k,v in pairs(expected) do if s[k] ~= v then return label .. " " .. k end end
end

local function check_baselines(h,b)
    for _,role in ipairs({"A","B"}) do
        local a,src = role=="A", b[role]
        local epoch,player,peer,pid = a and 4 or 5,a and 31 or 32,a and 91 or 92,a and 83 or 84
        local admission, pub, log = src.admission, src.publication, role .. ".log"
        if admission.kind ~= "admittedPeer" or admission.epoch ~= epoch then return role.." missing or duplicate admission" end
        if admission.peer ~= peer or admission.player ~= player then return role.." admission identity" end
        if not h.integer(admission.tick) or admission.tick >= b.segment-4 then return role.." admission tick" end
        if not src.tick then return "Missing client snapshots" end
        local v = h.view(h.snapshot(epoch,src.tick,src.owner,src.position,src.revision,src.contacts,src.baseline))
        if not v then return "Malformed client snapshot" end
        if not v.baseline then return "Missing first client baseline" end
        local why = fields(src.record,{role=role,attempt=1,identity=pid,log=log,baselineEpoch=epoch},role.." registration")
            or fields(src.header,{kind="capture",schemaVersion=1,role="client",runId=171,sessionId=172,process=pid},role.." checkpoint")
            or fields(src.phase,{role=role,attempt=1,process=pid,log=log,line=2,tick=v.tick,epoch=v.epoch,
                    signal="supplemental-"..role:lower().."-baseline"},role.." phase")
        if why then return why end
        if v.epoch ~= epoch or v.bodyId ~= b.body or v.tick < admission.tick or
           v.tick > b.segment-812+(a and 20 or 784) or not h.equal(v.positionMm,{-100,0,0}) or
           v.contacts ~= 0 or v.owner ~= (a and "None" or 31) then return role.." selected baseline" end
        if not h.matches(pub,{kind="publishState",peer=peer,epoch=epoch,tick=v.tick}) then
            return role.." baseline publication count"
        end
        if not h.integer(pub.sequence) or not h.integer(admission.sequence) or pub.sequence <= admission.sequence or
           not h.matches(pub.state,{bodyId=b.body, owner=v.owner,revision=v.revision,contacts=v.contacts}) then
            return role.." baseline state"
        end
        if not h.equal(pub.state.positionMm,v.positionMm) then return role.." baseline position" end
    end
    return "pass"
end

-- Return the observed outcome separately from the selected, typed witness.
function witness(h, rows, leg, anchor)
    local ends = h.filter(rows,"kind","gameplayTrialEnd")
    if #ends == 0 then return "unavailable" end
    if #ends ~= 1 then return "Repeated selected Host finish" end
    local r, final = ends[1],anchor+57
    if r.leg ~= leg or not h.integer(r.sequence) or not h.integer(r.tick,0) or r.finalTick ~= final or
        (r.result ~= "finished" and r.result ~= "lost" and r.result ~= "refused" and r.result ~= "unfinished") then
        return "Malformed or mismatched selected Host finish"
    end
    if r.result ~= "finished" then return "unavailable" end
    if r.tick ~= final then return "Selected Host finish tick differs" end
    local commits = h.filter(h.filter(rows,"kind","laneCommit"),"tick",final)
    if #commits == 0 then return "unavailable" end
    local c = commits[1]
    if #commits ~= 1 or c.snapshotStatus ~= "observed" or type(c.snapshot) ~= "table" or
       h.count(c.snapshot)==0 or not h.integer(c.sequence) or rows[c.sequence+1] ~= c or
       rows[r.sequence+1] ~= r or c.sequence >= r.sequence then
        return "Selected final lane commit shape or order differs"
    end
    local first = rows[1]
    return "bound",{Kind=r.kind,Run=first.runId,Session=first.sessionId,HostProcess=first.process,
        Leg=r.leg,Mode=h.policy(leg).mode,Tick=r.tick,FinalTick=r.finalTick,SourceSequence=r.sequence,
        LaneCommitSequence=c.sequence,Result=r.result}
end

function retained(h, stored, observed)
    if type(stored) ~= "table" then return "Missing reviewed launcher observedFinish" end
    for _,key in ipairs({"Run","Session","HostProcess","Tick","FinalTick","SourceSequence","LaneCommitSequence",
                       "Kind","Leg","Mode","Result"}) do
        if stored[key] ~= observed[key] or
           (type(stored[key]) ~= "string" and not h.integer(stored[key])) then return "Selected finish differs in " ..key end
    end
    return "pass"
end

function run(p,s)
    local h = p.common
    if s.family == "baselines" then
        local fixture = baseline_fixture(s.anchor)
        h.edits(fixture,s.edits)
        return check_baselines(h,fixture)
    end
    local final = s.anchor+57
    local rows = {{kind="authorityCapture",schemaVersion=1,runId=100,sessionId=100,process=201},
        {kind="laneCommit",tick=final,sequence=1,snapshotStatus="observed",snapshot={tick=final}},
        {kind="gameplayTrialEnd",leg=s.leg,tick=final,finalTick=final,sequence=2,result="finished"}}
    local result, actual = witness(h,rows,s.leg,s.anchor)
    assert(result=="bound" and final==s.finalTick,"missing independent retained witness")
    local stored={Kind="gameplayTrialEnd",Run=100,Session=100,HostProcess=201,Mode=h.policy(s.leg).mode,
          Leg=s.leg,Tick=final,FinalTick=final,SourceSequence=2,LaneCommitSequence=1,Result="finished",AuthorityClosed=false}
    if s.field then
        assert(stored[s.field] ~= nil, "unknown retained field")
        stored[s.field] = s.change == "increment" and stored[s.field]+1 or "other"
    elseif s.operation=="missing-retained-finish" then stored=nil
    else assert(s.operation=="matching-retained-finish", "unknown retained case") end
    return retained(h,stored,actual)
end
