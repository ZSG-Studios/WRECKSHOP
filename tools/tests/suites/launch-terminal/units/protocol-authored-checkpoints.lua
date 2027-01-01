local compatible = string.rep("A",64)
local incompatible = string.rep("B",64)

local function fixture(work)
    local a_rows, b_rows, phases = {}, {}, {}
    local a = {epoch="1", peer=101, player=7, sequence=1}
    local b = {epoch="2", peer=102, player=8, sequence=500}
    local obs = {decimal=tostring, commits={}, journal={}, admissions={ [a.epoch]=a,[b.epoch]=b }}
    local records = {
        A={attempt=1,identity=1001}, B={attempt=2,identity=1002,stdout=path.join(work,"B.log")},
        Incompatible={attempt=1,issuedEvidenceId="fixture-issue",stdout=path.join(work,"Incompatible.log")}
    }
    io.writefile(records.B.stdout,"fixture B output\n",{encoding="binary"})
    io.writefile(records.Incompatible.stdout,"fixture refused output\n",{encoding="binary"})
    function obs.client_rows(record,closed)
        assert(closed,"expected closed fixture observations")
        if record==records.A then return a_rows end
        assert(record==records.B,"unexpected fixture role")
        return b_rows
    end
    function obs.read_lines(file,consume,closed)
        assert(file==records.Incompatible.stdout and closed,"expected closed candidate source")
        consume(assert(io.readfile(file,{encoding="binary"})),1,file)
    end
    local function sample(name,actor,tick,sequence,x,hits,revision,owner,baseline)
        local rows=actor==a and a_rows or b_rows
        local record=actor==a and records.A or records.B
        local row={bodyId="1",positionMm={x,0,0},owner=owner and tostring(a.player),contacts=hits,revision=tostring(revision),process=record.identity,
            baseline=baseline,epoch=actor.epoch,tick=tick,line=#rows+1,originalRef=name}
        table.insert(rows,row)
        phases[name]=row
        local state={bodyId=1,positionMm={x,0,0},owner=owner and a.player,contacts=hits,revision=revision}
        obs.commits[tick]=obs.commits[tick] or {sequence=sequence,snapshot=state}
        obs.journal[sequence+1]={kind="publishState",epoch=actor.epoch,peer=actor.peer,tick=tick,
            sequence=sequence+1,state=state}
    end
    sample("a-baseline",a,377,10,-100,0,0,nil,true)
    sample("a-entry",a,2785,20,10,1,13,true,false)
    sample("a-held-inside",a,2845,30,10,1,13,true,false)
    sample("a-exit",a,2885,40,100,1,23,true,false)
    phases["protocol-refusal"]={kind="protocolRefused",sequence=50,tick=3020,evidenceId="fixture-issue",reason="protocol-mismatch",
        expectedProjectSha256=compatible,observedProjectSha256=incompatible,originalRef="fixture Host authority"}
    obs.journal[50]=phases["protocol-refusal"]
    sample("protocol-a-after",a,3026,60,100,1,23,true,false)
    sample("a-at-b",a,3250,510,100,1,23,true,false)
    sample("b-first-join",b,3250,512,100,1,23,true,true)
    return records,phases,obs
end

local function shift(phases,obs,name,field,value)
    local row=assert(phases[name])
    local function change(state)
        if field=="x" then
            state.positionMm[1]=value
        elseif field=="owner" then
            state.owner=value
        else
            state.contacts=value
        end
    end
    change(row)
    change(obs.commits[row.tick].snapshot)
    for _,publication in pairs(obs.journal) do
        if publication.tick==row.tick and publication.epoch==row.epoch then change(publication.state) end
    end
end

function check(ctx,work)
    local opt={rootdir=ctx.root,anonymous=true}
    local data=import("tools.pipeline.core.data",opt)
    local planner=import("tools.pipeline.domains.daybreak.plan",opt)
    local protocol=import("tools.pipeline.domains.daybreak.protocol",opt)
    local pcall=import("lib.lua.pcall",{anonymous=true})
    local stock=data.read(path.join(ctx.root,"tools/pipeline/domains/gameplay/plan/stock.json"))
    local plan=planner.make({root=ctx.root,work_dir=work},{mode="Protocol"},stock,2701,1)
    local records,phases,obs=fixture(work)
    local refusal=phases["protocol-refusal"]
    local cutoff=plan.Signals["protocol-refusal"].ByTick
    assert(protocol.refusal(obs,records.Incompatible,phases["a-exit"],compatible,incompatible,cutoff)==refusal,
        "nominal authored refusal join failed")
    local refusal_tick=refusal.tick
    refusal.tick=cutoff
    assert(not pcall(protocol.refusal,obs,records.Incompatible,phases["a-exit"],compatible,incompatible,cutoff),
        "exclusive Protocol cutoff accepted a boundary event")
    refusal.tick=refusal_tick
    assert(protocol.verify(plan,records,phases,obs,compatible,incompatible).status=="original-protocol-sources-retained",
        "nominal Protocol checkpoint join failed")

    local function reject(reason)
        local ok,problem=pcall(protocol.verify,plan,records,phases,obs,compatible,incompatible)
        assert(not ok and tostring(problem):find(reason,1,true),"expected Protocol refusal: "..reason)
    end
    local function reject_checkpoint(name)
        reject("original Protocol authored checkpoint differs: "..name)
    end
    for _,name in ipairs({"a-baseline","a-entry","a-held-inside","a-exit","b-first-join"}) do
        local hits=phases[name].contacts
        shift(phases,obs,name,"contacts",hits+1)
        reject_checkpoint(name)
        shift(phases,obs,name,"contacts",hits)
        local x=phases[name].positionMm[1]
        shift(phases,obs,name,"x",x+10)
        reject_checkpoint(name)
        shift(phases,obs,name,"x",x)
    end
    shift(phases,obs,"a-baseline","owner","7")
    reject_checkpoint("a-baseline")
    shift(phases,obs,"a-baseline","owner",nil)
    for _,name in ipairs({"a-entry","a-held-inside","a-exit","b-first-join"}) do
        shift(phases,obs,name,"owner","8")
        reject_checkpoint(name)
        shift(phases,obs,name,"owner","7")
    end
    for _,name in ipairs({"a-exit","protocol-a-after","a-at-b","b-first-join"}) do
        shift(phases,obs,name,"x",90)
    end
    reject_checkpoint("a-exit")
    for _,name in ipairs({"a-exit","protocol-a-after","a-at-b","b-first-join"}) do
        shift(phases,obs,name,"x",100)
    end

    local entry=phases["a-entry"]
    local clone={}
    for key,value in pairs(entry) do clone[key]=value end
    phases["a-entry"]=clone
    reject("original Protocol A checkpoint source differs")
    phases["a-entry"]=entry
    entry.process=records.B.identity
    reject("original Protocol A source identity differs")
    entry.process=records.A.identity
    entry.line=phases["a-held-inside"].line
    reject("original Protocol A checkpoint order differs")
    entry.line=2

    local publication=obs.journal[21]
    obs.journal[21]=nil
    reject("original protocol recipient publication missing")
    obs.journal[21]=publication
    obs.journal[22]=publication
    reject("ambiguous original protocol occurrence")
    obs.journal[22]=nil
    local peer=publication.peer
    publication.peer=obs.admissions["2"].peer
    reject("original protocol recipient publication missing")
    publication.peer=peer

    local expected=plan.Expected["a-entry"]
    plan.Expected["a-entry"]=nil
    reject("original Protocol authored checkpoint missing: a-entry")
    plan.Expected["a-entry"]=expected
    expected.Owner="B"
    reject("unknown Protocol authored owner: a-entry")
    expected.Owner="A"
    plan.Expected["a-baseline"].Attempt="A:2"
    reject("original Protocol authored attempt differs: a-baseline")
    plan.Expected["a-baseline"].Attempt="A:1"
    plan.Expected["b-first-join"].Attempt="B:1"
    reject("original Protocol authored attempt differs: b-first-join")
    plan.Expected["b-first-join"].Attempt="B:2"
    assert(protocol.verify(plan,records,phases,obs,compatible,incompatible).status=="original-protocol-sources-retained",
        "restored Protocol checkpoint join failed")
    return true
end
