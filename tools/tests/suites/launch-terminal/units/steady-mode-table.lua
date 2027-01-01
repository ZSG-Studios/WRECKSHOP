-- Offline: the script table, the Host assertions on a built journal, and each
-- refusal. No process is started. Without the steady file the import fails.
function check(ctx)
    local opt={rootdir=ctx.root,anonymous=true}
    local pcall=import("lib.lua.pcall",{anonymous=true})
    local steady=import("tools.pipeline.domains.daybreak.steady_startup",opt)
    local anchor,null=10000,{}
    local ids={A={player="11",epoch="1"},B={player="22",epoch="2"}}
    local function decimal(v) return tostring(v) end

    assert(#steady.rows("A")==2572 and #steady.rows("B")==1929,"steady input counts differ")
    for _,player in ipairs({"A","B"}) do
        local previous=-1
        for _,row in ipairs(steady.rows(player)) do
            assert(row.target>previous,"steady targets repeat or fall")
            previous=row.target
        end
    end
    assert(steady.script("A",anchor):sub(1,17)=="9994 10000 take\n9","steady script form differs")

    -- A Host that settles due inputs exactly as scripted.
    local function world()
        local inputs={}
        for _,player in ipairs({"A","B"}) do
            for sequence,row in ipairs(steady.rows(player)) do
                table.insert(inputs,{player=player,target=row.target,action=row.action,sequence=sequence})
            end
        end
        -- A Release settles before the Take of the same tick (lower sequence).
        table.sort(inputs,function(a,b)
            if a.target~=b.target then return a.target<b.target end
            return a.action=="release" and b.action~="release"
        end)
        local journal,commits={},{}
        local owner,revision,x,at=nil,2,-100,1
        for offset=-1,4557 do
            local before,direction,request=x,nil,nil
            while inputs[at] and inputs[at].target==offset do
                local input=inputs[at];at=at+1
                local id=ids[input.player]
                table.insert(journal,{kind="host_input_collected",epoch=id.epoch,targetTick=anchor+offset,
                    collectedTick=anchor+offset-1,player=id.player,inputSequence=input.sequence,action=input.action})
                if input.action=="release" then
                    owner=nil;revision=revision+1
                else
                    local row={kind="appliedLaneInput",player=id.player,tick=anchor+offset,action=input.action}
                    if input.action=="take" then
                        row.beforeOwner=owner or null;row.beforeRevision=revision
                        owner=id.player;revision=revision+1
                        row.afterOwner=owner;row.afterRevision=revision
                    else
                        direction=input.action=="right" and 1 or -1
                        request=offset
                        row.requestId=request;row.beforeXMm=x
                        x=x+(input.action=="right" and 10 or -10);row.afterXMm=x
                        assert(x>=-100 and x<=110,"steady route leaves its range")
                    end
                    table.insert(journal,row)
                end
            end
            commits[anchor+offset]={beforeXMm=before,afterXMm=x,committedDirection=direction or null,requestId=request or null,
                snapshot={owner=owner or null,revision=revision}}
        end
        table.insert(journal,{kind="hostStop",debt=0,appExitCode=0})
        return journal,commits,{complete=true,droppedRecords=0}
    end
    local function verify(journal,commits,footer)
        return steady.verify(journal,commits,footer,anchor,ids,null,decimal)
    end
    local result=verify(world())
    assert(result.moves.A==2564 and result.moves.B==1923 and result.handoffs==6 and result.finalReleaseTick==anchor+4497,
           "steady result differs")

    -- Each refusal must be the one this change causes, not any failure.
    local function because(name,reason,ok,problem)
        assert(not ok,"steady run accepted: "..name)
        assert(tostring(problem):find(reason,1,true),"steady "..name.." refused for another reason")
    end
    local function refused(name,change,reason)
        local journal,commits,footer=world()
        change(journal,commits,footer)
        because(name,reason,pcall(verify,journal,commits,footer))
    end
    refused("dropped record",function(_,_,footer) footer.droppedRecords=1 end,"steady capture incomplete")
    refused("tick debt",function(journal) journal[#journal].debt=1 end,"steady Host stop differs")
    refused("missing input",function(journal) table.remove(journal,1) end,"steady input not collected at anchor+0")
    refused("late input",function(journal) journal[1].collectedTick=anchor+5 end,"steady input collected late")
    refused("handoff order",function(_,commits) commits[anchor+1285].snapshot.owner=null end,
        "steady same-tick handoff differs")
    refused("same-tick handoff lost its last Move commit",function(_,commits)
        local row=commits[anchor+1284]
        row.afterXMm=row.beforeXMm;row.committedDirection=null;row.requestId=null
    end,"steady last Move commit differs at anchor+1284")
    refused("missing sixtieth stationary commit",function(_,commits) commits[anchor+4557]=nil end,
        "steady commit missing at anchor+4557")
    refused("sixtieth commit jumps despite zero row delta",function(_,commits)
        local row=commits[anchor+4557]
        row.beforeXMm=row.beforeXMm+10;row.afterXMm=row.afterXMm+10
    end,"lane claimed or moving after the final Release")
    refused("claimed after the end",function(_,commits) commits[anchor+4557].snapshot.owner="11" end,
        "lane claimed or moving after the final Release")

    -- A later journal copy of one input, as a resend leaves it.
    local function copy(journal,index,change)
        local row={}
        for key,value in pairs(journal[index]) do row[key]=value end
        for key,value in pairs(change or {}) do row[key]=value end
        table.insert(journal,#journal,row)
    end
    local function find(journal,kind,action)
        for index,row in ipairs(journal) do
            if row.kind==kind and row.action==action then return index end
        end
        raise("built journal lacks "..kind.." "..action)
    end
    local repeated,repeated_commits,repeated_footer=world()
    copy(repeated,1)
    copy(repeated,1,{collectedTick=anchor+3})
    assert(verify(repeated,repeated_commits,repeated_footer).moves.A==2564,"agreeing repeats refused")
    refused("repeat with another action",function(journal) copy(journal,1,{action="release"}) end,
        "steady repeated input differs")
    refused("repeat with another sequence",function(journal) copy(journal,1,{inputSequence=9}) end,
        "steady repeated input differs")
    refused("late first arrival",function(journal)
        copy(journal,1);journal[1].collectedTick=anchor+5
    end,"steady input collected late")
    refused("wrong Release action",function(journal)
        journal[find(journal,"host_input_collected","release")].action="take"
    end,"steady collected input differs")
    refused("second applied row",function(journal) copy(journal,find(journal,"appliedLaneInput","right")) end,
        "steady input applied twice")
    refused("revision change after the final Release",function(_,commits)
        local row=commits[anchor+4500].snapshot;row.revision=row.revision+1
    end,"lane claimed or moving after the final Release")

    -- A missed row is named for both sides.
    local journal,commits,footer=world()
    table.remove(journal,1)
    local host
    because("missing input","steady input not collected at anchor+0",
        pcall(steady.verify,journal,commits,footer,anchor,ids,null,decimal,function(miss) host=miss end))
    assert(host and host.role=="A" and host.offset==0 and host.action=="take" and host.targetTick==anchor,
           "Host miss not named")
    local client=steady.script_miss("B",anchor,
        "x\nclient input script missed target 10644 at confirmed tick 10650\n")
    assert(client.role=="B" and client.row==2 and client.offset==644 and client.action=="right" and
           client.confirmedTick==10650,"client miss not named")
    assert(steady.script_miss("B",anchor,"quiet\n")==nil,"miss without a miss line")

    local offered={}
    for _=1,1929 do
        table.insert(offered,"client_input local_us=1 epoch=2")
        table.insert(offered,"client_outcome local_us=1 refusal=None")
    end
    local function lines(list)
        return function(consume) for _,line in ipairs(list) do consume(line) end end
    end
    assert(steady.check_stdout("B",lines(offered))==1929,"steady offers differ")
    table.insert(offered,"client_outcome local_us=1 refusal=Some(NotOwner)")
    because("refused input","steady client input refused",pcall(steady.check_stdout,"B",lines(offered)))

    steady.check_window(anchor,anchor+4800)
    because("early stop","steady window not finished before stop",
        pcall(steady.check_window,anchor,anchor+4799))

    -- An earlier run with compact images measured 19.8 s of starts, so a 20 s
    -- lead is too short. That ordinary images fit 45 s is unproved.
    assert(steady.anchor_lead()==2700,"steady anchor lead differs")

    -- The result reaches logs/ without local paths, only from the pinned collection.
    local identity=import("tools.pipeline.domains.gameplay.session.identity",opt)
    local data=identity.codec(path.join(ctx.root,"tools/pipeline/domains/gameplay"),
                              import("tools.pipeline.core.data",opt))
    local publisher=import("tools.pipeline.domains.launch.collection",opt)
    local function scratch()
        local made=path.join(ctx.root,".data/tmp/steady-unit-"..hash.uuid4():gsub("-",""))
        os.mkdir(made)
        return made
    end
    local root=scratch()
    local file=path.join(root,"daybreak-collection.json")
    data.write(file,{schemaVersion=1,mode="Steady",runId="case",outcomes={handoffs=6},
                     records={Host={stdout=root}}})
    local record={daybreakEvidence={sha256=hash.sha256(file):upper()}}
    publisher.publish_steady(root,record,data)
    local published=io.readfile(path.join(root,"logs","steady-result.json"))
    assert(published:find("handoffs",1,true) and not published:find("records",1,true),
           "published steady result differs")
    assert(record.logDirectory=="logs" and record.logSha256["steady-result.json"],"steady log pin missing")
    -- A fresh root, so prior logs/ cannot be what refuses a changed pin.
    local other=scratch()
    os.cp(file,path.join(other,"daybreak-collection.json"))
    local changed={daybreakEvidence={sha256=string.rep("0",64)}}
    because("changed collection","Changed original collection file",
        pcall(publisher.publish_steady,other,changed,data))
    assert(not os.exists(path.join(other,"logs")),"refused collection left logs")
    os.rm(other)
    os.rm(root)
    return true
end
