-- Drives the production selected-startup producer to its publication boundary.
-- The row, worker start and native answer are synthetic. No role is started.
function check(ctx,row,spec,work)
    assert(row.id=="selected-row-producer-boundary" and spec.id==row.id and
        spec.acceptedLength==8192 and spec.refusedLength==8193,"Unexpected producer boundary fixture")
    local opt={rootdir=ctx.root,anonymous=true}
    local data=import("tools.pipeline.core.data",opt)
    local pcall=import("lib.lua.pcall",{anonymous=true})

    -- The copy keeps every production line. Only the two launch imports, which
    -- need a staged game, are replaced and the module folder is kept original.
    local folder=path.join(ctx.root,"tools/pipeline/domains/daybreak")
    local source=io.readfile(path.join(folder,"trial_startup.lua"))
    source=source:gsub("os%.scriptdir%(%)",function() return string.format("%q",folder) end)
    local prelude=[[
local original_import=import
local function import(name,options)
    if name=="tools.pipeline.domains.launch.process" then return {environment=function() return {} end} end
    if name=="tools.pipeline.domains.launch.public" then return {trial_route=function() return {} end} end
    return original_import(name,options)
end
]]
    io.writefile(path.join(work,"trial_startup_fixture.lua"),prelude..source)
    local module=import("trial_startup_fixture",{rootdir=work,anonymous=true,nocache=true})

    local function run(length)
        local base=path.join(work,tostring(length))
        local root,cwd=path.join(base,"stage"),path.join(base,"cwd")
        os.mkdir(root)
        os.mkdir(cwd)
        local prefix='{"kind":"laneCommit","padding":"'
        local record=prefix..string.rep("x",length-#prefix-3)..'"}'
        local authority=path.join(base,"authority.jsonl")
        io.writefile(authority,'{"kind":"authorityCapture"}\n'..record.."\n",{encoding="binary"})

        local commit={kind="laneCommit",snapshotStatus="observed",sequence=1,originalRef="authority#2",originalRaw=record}
        local ready={kind="workerReady",incarnation=1,workerPid=4321,sequence=2,originalRef="authority#3",originalRaw="ready"}
        local pin=string.rep("A",64)
        local input={mode="GameplayZero",trial=true,trialRoot=root,trialCwd=cwd,verify=function() end,
            pins={StageManifestSha256=pin,TrialMismatchSha256=pin,
                  ArtifactSha256={server=pin,client=pin,worker=pin}}}
        local hook=module.prepare_trial({root=base,host="windows",work_dir=base,offline=false,launch_record={processes={}}},
            input,{},os.mclock()+60000,data)
        local owner={run=7,captures={Host=5},stock={Subject="fixture"},provider={},phases={},connection={},
            records={Host={identity=11,pid=1234,authority=authority,latest_tick=100}},
            obs={data=data,commits={[100]=commit},journal={commit,ready},
                 decimal=function(value) return string.format("%.0f",value) end},
            budget=function() end,scan=function() end}
        hook.initialize(owner)
        io.writefile(path.join(base,"worker.log.lifetime-1.jsonl"),
            '{"schema":1,"event":"started","incarnation":1,"pid":4321,"parentPid":1234,"birthId":"99",'..
            '"parentBirthId":"88","sourceId":"windows-host-1234-88","startedRef":"worker.log.lifetime-1.jsonl#1",'..
            '"startSequence":1}\n',{encoding="binary"})
        local built,reason=pcall(hook.build_plan,100)

        local selection,pending=path.join(root,"game-selection.bin"),path.join(root,"game-selection.pending")
        local ops={check=function()
            local raw=io.readfile(selection,{encoding="binary"})
            io.writefile(path.join(root,"game-acceptance.bin"),
                "WSGTRES1"..raw:sub(9,440)..string.char(1)..string.rep("\0",71),{encoding="binary"})
        end}
        local bound,proof=pcall(hook.barrier,"supplemental-host-bound",
            {role="Host",pid=1234,native_capture=5,identity=11},ops)
        return built,tostring(reason),bound,proof,selection,pending
    end

    local built,reason,bound,proof,selection,pending=run(spec.acceptedLength)
    assert(built,"8192-byte row was refused: "..reason)
    assert(bound,"8192-byte row was not published and bound: "..tostring(proof))
    assert(os.isfile(selection) and os.filesize(selection)==512 and not os.exists(pending),
        "8192-byte selection was not published")

    built,reason,bound,proof,selection,pending=run(spec.refusedLength)
    assert(not built and reason:find("exceeds the 8192-byte envelope",1,true),
        "8193-byte row was not refused by the producer: "..reason)
    assert(not bound and tostring(proof):find("selected Host binding reused",1,true),
        "refused row still reached the publication boundary")
    assert(not os.exists(selection) and not os.exists(pending),"refused row published a selection")
    return {result="pass",acceptedBytes=spec.acceptedLength,refusedBytes=spec.refusedLength,
            publishedOnAccept=true,nothingPublishedOnRefusal=true}
end
