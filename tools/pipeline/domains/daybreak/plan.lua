local json=import("core.base.json",{anonymous=true})
local pcall=import("lib.lua.pcall",{anonymous=true})
local bytes=import("core.base.bytes",{anonymous=true})
local function sha(raw) return hash.sha256(bytes.new(raw)):upper() end
local function copy(row) local out={};for k,v in pairs(row) do out[k]=v end;return out end
local function publish(file,raw)
    assert(not os.exists(file) and not os.islink(file),"preserving original authored script")
    local f=assert(io.open(file,"wb"))
    -- Xmake sandbox write raises on failure and deliberately returns nothing.
    local wrote=pcall(function() f:write(raw) end)
    local closed,result=pcall(f.close,f)
    assert(wrote,"original authored script write failed; partial source preserved")
    assert(closed and result==true,"original authored script closure failed; source preserved")
    assert(hash.sha256(file):upper()==sha(raw),"original authored script changed")
    return {Path=file,Sha256=sha(raw)}
end
-- The Hostless quit before a first baseline (WS-184). No server exists, so there
-- is no anchor. The client still needs a script, so it gets the first stock row.
function pending(ctx,input,stock)
    assert(input.mode=="PendingConnection" and stock.SchemaVersion==1 and stock.Experience=="movement",
        "original pending connection selection differs")
    local m=import("tools.pipeline.domains.gameplay.plan.materialize",{rootdir=ctx.root,anonymous=true})
    local directory=path.join(ctx.work_dir,"scenario-inputs")
    assert(not os.exists(directory),"original script directory already exists");os.mkdir(directory)
    local row=assert(m.script(stock.Scripts["A:1"],stock.MinimumAnchorLeadTicks):match("^[^\n]*\n"),"empty original A script")
    local script=publish(path.join(directory,"pending-connection-a.txt"),row)
    local p={SchemaVersion=1,Mode=input.mode,Subject=stock.Subject,Experience=stock.Experience,
        Scripts={["A:1"]=script},Signals={},Expected={},ProtectedControls={},BlankSteps={},
        Steps={{Action="Start",Role="A",Attempt=1,Script=script.Path,ScriptSha256=script.Sha256},
            {Action="Stop",Role="A",Attempt=1,Mode="Clean",PendingConnection=true}}}
    local file=path.join(ctx.work_dir,"materialized-plan.json")
    publish(file,json.encode(p,{pure=true,orderkeys=true}).."\n")
    return p,file
end

-- The steady two-client run (WS-063, WS-090). Its scripts and steps are fixed in
-- steady_startup.
function steady(ctx,input,stock,anchor,source_tick)
    local owner=import("steady_startup",{rootdir=os.scriptdir(),anonymous=true})
    local directory=path.join(ctx.work_dir,"scenario-inputs")
    assert(not os.exists(directory),"original script directory already exists");os.mkdir(directory)
    local scripts={["A:1"]=publish(path.join(directory,"A.txt"),owner.script("A",anchor)),
        ["B:1"]=publish(path.join(directory,"B.txt"),owner.script("B",anchor))}
    local p=owner.plan(input,stock,anchor,source_tick,scripts)
    local file=path.join(ctx.work_dir,"materialized-plan.json")
    publish(file,json.encode(p,{pure=true,orderkeys=true}).."\n")
    return p,file
end

function make(ctx,input,stock,anchor,source_tick)
    assert(stock.SchemaVersion==1 and stock.Experience=="movement" and stock.TickRateHz==60 and
        stock.InputLeadTicks==6 and stock.MinimumAnchorLeadTicks==300 and stock.BeforeB=="a-exit" and
        #stock.Samples==25 and #stock.Steps==46,"original first-playable recipe differs")
    assert(anchor%1==0 and source_tick>0 and anchor-source_tick>=stock.MinimumAnchorLeadTicks,"original anchor lead differs")
    local m=import("tools.pipeline.domains.gameplay.plan.materialize",{rootdir=ctx.root,anonymous=true})
    local p={SchemaVersion=1,Mode=input.mode,Subject=stock.Subject,Experience=stock.Experience,AnchorTick=anchor,
        AnchorSourceTick=source_tick,AnchorLeadTicks=anchor-source_tick,BeforeB=stock.BeforeB,Scripts={},Steps={},
        Signals={["host-ready"]={Kind="HostReady",SourceRole="Host"}},Expected={},ProtectedControls={},BlankSteps={}}
    local directory=path.join(ctx.work_dir,"scenario-inputs")
    assert(not os.exists(directory),"original script directory already exists");os.mkdir(directory)
    if input.mode=="Full" then
        -- The caller supplies the independently reviewed original case. A mode,
        -- a digest or an available fixture is never a case selection.
        local selection=assert(input.d29,"explicit reviewed D29 case required")
        local exercise=selection.Case
        assert(exercise=="FullDisplay" or exercise=="AddonDenial","original D29 exercise missing or contradictory")
        local display=assert(input.display,"original pinned display separation required")
        assert(display.Subject=="per-player-display" and display.SeparateSubject=="addon-read-denial" and
            display.ResumeMovementBefore==1280 and #display.DisplayFences==3 and
            table.concat(display.DenialControls,"|")=="position-hidden|contact-hidden|grants-restored",
            "original D29 separation differs")
        local roles={["A:1"]="A",["B:1"]="B",["B:2"]="BClean",["B:3"]="BCrash"}
        local script_count=0
        for key,blocks in pairs(stock.Scripts) do
            local role=assert(roles[key],"unrelated original Full script")
            assert(key~="B:3","original third B must remain passive")
            p.Scripts[key]=publish(path.join(directory,role..".txt"),m.script(blocks,anchor))
            script_count=script_count+1
        end
        assert(script_count==3 and p.Scripts["A:1"] and p.Scripts["B:1"] and p.Scripts["B:2"],
            "original Full script membership differs")
        local active_b,waiting=nil,{}
        for _,original in ipairs(stock.Steps) do
            local row=copy(original)
            if row.Before then row.BeforeTick=anchor+row.Before;row.Before=nil end
            if row.Action=="Control" then
                assert(row.Role=="Host" and row.Control and row.BeforeTick,"original Full control incomplete")
                row.Provider="Daybreak";table.insert(p.ProtectedControls,row.Control)
            elseif row.Action=="Start" and row.Role~="Host" then
                local player=row.Role
                local key=player..":"..tostring(row.Attempt)
                row.Player=player;row.Participant=key;row.Role=assert(roles[key],"original Full role differs")
                if player=="B" then active_b=row.Role end
                if row.Script then
                    assert(row.Script==key and p.Scripts[key],"original Full script association differs")
                    row.Script=p.Scripts[key].Path;row.ScriptSha256=p.Scripts[key].Sha256
                end
            elseif row.Role=="B" then row.Role=assert(active_b,"original B occurrence missing") end
            if row.Action=="Wait" then
                assert(not waiting[row.Signal],"duplicate original Full signal")
                waiting[row.Signal]=row.Role
            end
            table.insert(p.Steps,row)
        end
        assert(#p.ProtectedControls==10,"original Full control inventory differs")
        for _,sample in ipairs(stock.Samples) do
            local role=assert(waiting[sample.Id],"original Full checkpoint missing")
            p.Expected[sample.Id]=copy(sample)
            local signal={SourceRole=role,Stream=role=="Host" and "trace" or "stdout"}
            if sample.By then
                signal.Kind="FirstBaseline";signal.ByTick=anchor+sample.By
                signal.Attempt=tonumber(sample.Attempt:match("^[AB]:(%d+)$"))
                assert(signal.Attempt and roles[sample.Attempt]==role,"original Full baseline role differs")
            else
                signal.Kind="ConfirmedTick";signal.Tick=anchor+sample.Tick
                if sample.RequiresPeerExpiry then
                    local expiry=sample.RequiresPeerExpiry
                    assert(expiry.Attempt=="B:2" and expiry.TimeoutSeconds==10 and expiry.Before==3440,
                        "original Full expiry requirement differs")
                    signal.Kind="ConfirmedTickAfterPeerExpiry"
                    signal.RequiresPeerExpiry={Player="B",Attempt=2,TimeoutSeconds=expiry.TimeoutSeconds,
                        BeforeTick=anchor+expiry.Before,ProcessRole="BClean"}
                end
            end
            p.Signals[sample.Id]=signal
        end
        p.BlankSteps={};for _,row in ipairs(stock.BlankSteps) do table.insert(p.BlankSteps,copy(row)) end
        assert(#p.BlankSteps==3,"original blank menu branch differs")
        p.Signals["blank-menu-camera"]={Kind="BlankMenuCamera",SourceRole="Blank"}
        local schedule={SchemaVersion=1,AnchorTick=anchor,Requests={}}
        local names={"HidePosition","HideContact","Restore"}
        local prior={"movement-denied","position-hidden","contact-hidden"}
        local samples={"position-hidden","contact-hidden","grants-restored"}
        for i,fence in ipairs(display.DisplayFences) do
            assert(fence.Step==names[i] and fence.Prior==prior[i] and fence.Sample==samples[i] and
                fence.Wake==1240+(i-1)*80 and fence.Before==1280+(i-1)*80,"original display fence differs")
            local item={Step=fence.Step,PriorTick=p.Signals[fence.Prior].Tick,SampleTick=p.Signals[fence.Sample].Tick,
                WakeTick=anchor+fence.Wake,BeforeTick=anchor+fence.Before}
            assert(item.PriorTick<item.WakeTick and item.WakeTick<item.BeforeTick and item.BeforeTick<item.SampleTick,
                "original display ordering differs")
            table.insert(schedule.Requests,item)
        end
        -- Reuse only the pure reviewed projection: no historical receipt or
        -- historical publication identities enter current materialization.
        p.OriginalSteps=p.Steps;p.OriginalProtectedControls=p.ProtectedControls
        p.OriginalStepCount=46;p.OriginalSampleCount=25;p.OriginalDeliveryCount=44
        p=m.projection(p,schedule,display,anchor,exercise)
        assert(#p.Steps==(exercise=="FullDisplay" and 44 or 46) and
            #p.ProtectedControls==(exercise=="FullDisplay" and 8 or 10),"selected Full inventory differs")
        if exercise=="FullDisplay" then
            local prior_row
            for _,row in ipairs(p.Steps) do
                if row.Action=="Control" and row.Control=="grants-restored" then
                    assert(prior_row and prior_row.Action=="Wait" and prior_row.Signal=="movement-denied" and
                        row.BeforeTick==anchor+1280,"movement restoration is not at its original reviewed boundary")
                end
                prior_row=row
            end
        end
    elseif input.mode=="EarlyMovement" or input.mode=="Protocol" then
        local selected={};local last
        for _,sample in ipairs(stock.Samples) do
            if sample.Id=="a-baseline" or sample.Id=="a-entry" or sample.Id=="a-held-inside" or sample.Id=="a-exit" or sample.Id=="b-first-join" then
                selected[sample.Id]=sample;p.Expected[sample.Id]=copy(sample)
                if sample.Id=="a-exit" then last=anchor+sample.Tick end
            end
        end
        assert(last and selected["b-first-join"].By,"original early checkpoint inventory differs")
        local full=m.script(stock.Scripts["A:1"],anchor);local prefix={}
        for line in full:gmatch("([^\n]+)\n") do
            local target=tonumber(line:match("^%d+ (%d+) [a-z]+$"));assert(target,"invalid original authored row")
            if target<=last then table.insert(prefix,line.."\n") end
        end
        assert(#prefix>0,"empty original A prefix")
        p.Scripts["A:1"]=publish(path.join(directory,"early-movement-a.txt"),table.concat(prefix))
        for _,original in ipairs(stock.Steps) do
            assert(original.Action=="Start" or original.Action=="Wait","original early prefix changed")
            local row=copy(original)
            if row.Action=="Start" then
                row.Attempt=row.Attempt or 1
                if row.Role=="A" then row.Script=p.Scripts["A:1"].Path;row.ScriptSha256=p.Scripts["A:1"].Sha256
                elseif row.Role=="B" then
                    row.Script=nil;row.ScriptSha256=nil
                    if input.mode=="Protocol" then
                        table.insert(p.Steps,{Action="ProbeProtocol",Role="Incompatible",Attempt=1});row.Attempt=2
                    end
                end
            elseif row.Signal~="host-ready" then
                local sample=assert(selected[row.Signal],"unrelated early signal")
                p.Signals[row.Signal]={SourceRole=row.Role,Kind=sample.By and "FirstBaseline" or "ConfirmedTick",
                    ByTick=sample.By and anchor+sample.By or nil,Tick=sample.Tick and anchor+sample.Tick or nil}
            end
            table.insert(p.Steps,row)
            if row.Signal=="b-first-join" then break end
        end
        assert(#p.Steps==(input.mode=="Protocol" and 10 or 9) and p.Steps[#p.Steps].Signal=="b-first-join","original early prefix inventory differs")
        if input.mode=="Protocol" then
            p.Expected["b-first-join"].Attempt="B:2"
            p.Signals["b-first-join"].Attempt=2
            p.Signals["protocol-refusal"]={Kind="ProtocolRefusal",SourceRole="Incompatible",ByTick=p.Signals["b-first-join"].ByTick}
        end
    elseif input.mode=="RejoinVariant" then
        assert(input.variant=="crash-rejoin-inside-timeout" or input.variant=="crash-rejoin-moving-owner" or input.variant=="concurrent-same-player","original variant selection differs")
        assert(input.registry and input.registry.SchemaVersion==1 and input.registry.TimeoutSeconds==10 and
            input.registry.TickRateHz==60 and input.registry.InputLeadTicks==6,"original variant registry differs")
        local selected=assert(input.registry.Variants[input.variant])
        local moving=input.variant=="crash-rejoin-moving-owner"
        local crash=input.variant=="crash-rejoin-inside-timeout" or moving
        assert(#selected.steps==14 and (moving and selected.scripts.A and not selected.scripts.BOriginal or not moving and selected.scripts.BOriginal and not selected.scripts.A) and selected.scripts.BReplacement,"original variant inventory differs")
        p.Variant=input.variant;p.ProofId=input.variant;p.TimeoutSeconds=input.registry.TimeoutSeconds
        p.PreIssuedReplacement=true
        p.Expected=copy(selected.expected);p.BeforeB="original-holds-after-entry"
        for _,name in ipairs(moving and {"A","BReplacement"} or {"BOriginal","BReplacement"}) do
            p.Scripts[name]=publish(path.join(directory,name..".txt"),m.script(selected.scripts[name],anchor))
        end
        p.Steps={}
        for _,original in ipairs(selected.steps) do
            local row=copy(original)
            if row.Tick then row.Tick=anchor+row.Tick end
            if row.By then row.ByTick=anchor+row.By;row.By=nil end
            if row.Before then row.BeforeTick=anchor+row.Before;row.Before=nil end
            if row.Action=="Start" and row.Role~="Host" then
                if (row.Role=="A" and not moving) or (row.Role=="BOriginal" and moving) then
                    assert(not row.Script and not row.ScriptSha256 and not p.Scripts[row.Role],
                        "original rejoin observer must remain passive")
                    row.Script=nil;row.ScriptSha256=nil
                else
                    local authored=assert(p.Scripts[row.Role],"original rejoin script absent")
                    row.Script=authored.Path;row.ScriptSha256=authored.Sha256
                end
            end
            table.insert(p.Steps,row)
            if row.Action=="Wait" then
                local role=({BOriginal="B",BReplacement="BClean"})[row.Role] or row.Role
                local kind=row.Signal=="host-ready" and "HostReady" or row.ByTick and
                    (role=="Host" and "NativeBeforeExpiry" or "FirstBaseline") or "ConfirmedTick"
                local public_kinds={["host-ready"]="HostReady",["variant-a-first-baseline"]="FirstBaseline",["replacement-first-baseline"]="FirstBaseline",
                    ["replacement-retired-old-peer-before-timeout"]="ReplacementInsideTimeout",["overlap-retired-old-generation"]="ConcurrentReplacement"}
                row.Kind=public_kinds[row.Signal] or "ConfirmedTick"
                p.Signals[row.Signal]={Kind=kind,SourceRole=role,Tick=row.Tick,ByTick=row.ByTick}
            end
        end
        if crash then
            p.Signals["variant-a-first-baseline"]={Kind="FirstBaseline",SourceRole="A",ByTick=anchor+93}
        end
        p.Signals["variant-original-first-baseline"]={Kind="FirstBaseline",SourceRole="B",ByTick=anchor+93}
        p.Signals["replacement-attempt"]={Kind="ReplacementFrame",SourceRole="BClean",ByTick=anchor+210}
        if input.variant=="concurrent-same-player" then
            p.Signals["variant-replacement-final-recipient"]={Kind="ConfirmedTick",SourceRole="BClean",Tick=anchor+254}
        end
    elseif input.mode=="OfflineLocal" or input.mode=="LaneLimit" then
        local blocks={A={{Tick=30,Action="take"}}}
        local checkpoints={}
        if input.mode=="OfflineLocal" then
            table.insert(blocks.A,{Tick=812,Action="right",Count=5});blocks.B={{Tick=850,Action="right"}}
            for i=812,816 do table.insert(checkpoints,{Id="offline-accepted-"..i,Offset=i,Xmm=-100+10*(i-811),Hits=i>=815 and 1 or 0}) end
            table.insert(checkpoints,{Id="offline-missing",Offset=817,Xmm=-50,Hits=1})
            table.insert(checkpoints,{Id="offline-b-refused",Offset=850,Xmm=-50,Hits=1})
            table.insert(checkpoints,{Id="offline-settled",Offset=856,Xmm=-50,Hits=1})
        else
            for _,leg in ipairs({{812,890,"left"},{1710,1,"left"},{1720,1,"right"},{1740,1799,"right"},{3548,1,"right"},{3558,1,"left"}}) do
                for offset=0,leg[2]-1,20 do table.insert(blocks.A,{Tick=leg[1]+offset,Count=math.min(20,leg[2]-offset),Action=leg[3]}) end
            end
            for _,row in ipairs({{"negative-limit",1701,"left",-8990,-9000},{"negative-outward",1710,"left",-9000,-9000},
                {"negative-recovery",1720,"right",-9000,-8990},{"lane-crossing-progress",2638},
                {"positive-limit",3538,"right",8990,9000},{"positive-outward",3548,"right",9000,9000},
                {"positive-recovery",3558,"left",9000,8990}}) do
                table.insert(checkpoints,{Id=row[1],Offset=row[2],Action=row[3],Before=row[4],After=row[5]})
            end
        end
        local prefix=input.mode=="OfflineLocal" and "offline" or "lane"
        local a=publish(path.join(directory,prefix.."-A.txt"),m.script(blocks.A,anchor));p.Scripts["A:1"]=a
        local b=blocks.B and publish(path.join(directory,prefix.."-B.txt"),m.script(blocks.B,anchor)) or nil
        if b then p.Scripts["B:1"]=b end
        p.BeforeB=prefix.."-a-owned"
        p.Signals[prefix.."-a-baseline"]={Kind="FirstBaseline",SourceRole="A",Attempt=1,ByTick=anchor+20}
        p.Signals[prefix.."-a-owned"]={Kind="ConfirmedTick",SourceRole="A",Tick=anchor+184}
        p.Signals[prefix.."-b-baseline"]={Kind="FirstBaseline",SourceRole="B",Attempt=1,ByTick=anchor+784}
        p.Steps={{Action="Start",Role="Host",Attempt=1},{Action="Wait",Role="Host",Signal="host-ready"},
            {Action="Start",Role="A",Attempt=1,Script=a.Path,ScriptSha256=a.Sha256},
            {Action="Wait",Role="A",Signal=prefix.."-a-baseline"},{Action="Wait",Role="A",Signal=prefix.."-a-owned"},
            {Action="Start",Role="B",Attempt=1,Script=b and b.Path or nil,ScriptSha256=b and b.Sha256 or nil},
            {Action="Wait",Role="B",Signal=prefix.."-b-baseline"}}
        p.Checkpoints=checkpoints
        for _,row in ipairs(checkpoints) do
            row.Tick=anchor+row.Offset
            p.Signals[row.Id]={Kind="ConfirmedTick",SourceRole="Host",Tick=row.Tick}
            table.insert(p.Steps,{Action="Wait",Role="Host",Signal=row.Id})
        end
    elseif input.mode=="H11" then
        assert(source_tick<1800 and anchor>=2726,"H11 fixed pre-offer interval differs")
        local base,final
        for _,sample in ipairs(stock.Samples) do
            if sample.Id=="a-baseline" then base=sample end
            if sample.Tick and (not final or sample.Tick>final) then final=sample.Tick end
        end
        assert(base and final and anchor+final>1800,"H11 original recovery tail unavailable")
        local script=publish(path.join(directory,"h11-original-a.txt"),m.script(stock.Scripts["A:1"],anchor))
        p.Scripts["A:1"]=script;p.ScriptSha256=script.Sha256;p.OpenSeconds=30;p.AlignedTick=1800
        p.Signals["h11-original-a-baseline"]={Kind="FirstBaseline",SourceRole="A",ByTick=math.min(anchor+base.By,1799)}
        p.Signals["h11-original-stock-recovery-tail"]={Kind="ConfirmedTick",SourceRole="Host",Tick=anchor+final}
        p.Steps={{Action="Start",Role="Host",Attempt=1},{Action="Wait",Role="Host",Signal="host-ready"},
            {Action="Start",Role="A",Attempt=1,Script=script.Path,ScriptSha256=script.Sha256},
            {Action="Wait",Role="A",Signal="h11-original-a-baseline"},
            {Action="Wait",Role="Host",Signal="h11-original-stock-recovery-tail"}}
    else
        raise("no source-reviewed clean-role plan for this selection")
    end
    for _,role in ipairs((input.mode=="RejoinVariant" or input.mode=="Full") and {} or input.mode=="H11" and {"A","Host"} or {"B","A","Host"}) do
        table.insert(p.Steps,{Action="Stop",Role=role,Attempt=input.mode=="Protocol" and role=="B" and 2 or 1,Mode="Clean"})
    end
    local file=path.join(ctx.work_dir,"materialized-plan.json")
    publish(file,json.encode(p,{pure=true,orderkeys=true}).."\n")
    return p,file
end