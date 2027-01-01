local next=import("lib.lua.next",{anonymous=true})
local key="WRECKSHOP_PROTOCOL_DEADLINE_SELECTION"
local producers={
    ["tools/pipeline/domains/daybreak/launch.lua"]="123D3FAC2E02E9BDA93BDA6E428848E8438316EE18E43A7FE876A8D0819357A6",
    ["tools/pipeline/domains/launch/capture.lua"]="EF7C3BA6F1406A5C854451DDB43D8B245EB13F9F52E23673D8DE54E25B8CD22C",
    ["tools/pipeline/domains/launch/session.lua"]="B55E1983B389BA81D0E36A1FA915F2480FFC0792B514EA41B0AF859C4ED70EC8"
}

local function compile(source)
    local function boundary(mark)
        local at=assert(source:find(mark,1,true),"Missing launcher boundary: "..mark)
        assert(not source:find(mark,at+#mark,true),"Ambiguous launcher boundary: "..mark)
        return at
    end
    local function section(first,last)
        local a,b=boundary(first),boundary(last)
        assert(a<b,"Reversed launcher boundaries")
        return source:sub(a,b-1)
    end
    local names=[[
        assert type tostring pairs ipairs math table path json import os hash pcall
        ctx input flags deadline e pins core opt stock provider
        records requests captures run run_root stage images connection
        obs path_guard role_image_hash session_order
        special compact_pin steady paired hostless full_public finished
        cutoff_observed wait_signal build frame_root observed_actor observed_host
        original_launch_attempt rejoin_hold replacement
    ]]
    local code={"function(env)"}
    for name in names:gmatch("%S+") do code[#code+1]="local "..name.."=env."..name end
    local sections={
        section("local attempts=", "-- The one planned quit"),
        section("function replacement_hold(", "local function preparation_stage(")
            :gsub("function replacement_hold","local function replacement_hold",1)
            :gsub("function same_name_arguments","local function same_name_arguments",1),
        section("    local deadline_capture=input.deadlineCapture","    local public=import("),
        section("    local deadline_coverage=false","    -- Supplied only by the trusted launcher"),
        section("    -- Supplied only by the trusted launcher","    provider.runtime_signals={}"),
        section("    local phases,worker_occurrences","    -- Cached original observations only."),
        section("    local function scan()","    local prepared,problem=pcall("),
        section("    local function recipe(role)","    -- Issued inside B's hold"),
        section("    function provider.request(role,attempt)","    function provider.confirm_start"),
        section("    function provider.started(role,attempt,pid,directory)","    function provider.paired_ready()"),
        section("    function provider.execute(ops)","        local control_window"),
        '        assert(false,"Unexpected non-Protocol continuation")\n    end',
        "return worker_occurrences,worker_starts,worker_stops\nend"
    }
    for _,block in ipairs(sections) do code[#code+1]=block end
    return assert(table.concat(code,"\n"):deserialize(),"Pinned launcher slices did not compile")
end

function check(ctx,work)
    local opt={rootdir=ctx.root,anonymous=true}
    local data=import("tools.pipeline.core.data",opt)
    local json=import("core.base.json",{anonymous=true})
    local pcall=import("lib.lua.pcall",{anonymous=true})
    local observations=import("tools.pipeline.domains.daybreak.observations",opt)
    local order=import("tools.pipeline.domains.daybreak.session_order",opt)
    local guard=import("tools.pipeline.domains.daybreak.path_guard",opt)
    local stock=data.read(path.join(ctx.root,"tools/pipeline/domains/gameplay/plan/stock.json"))
    for file,digest in pairs(producers) do
        assert(hash.sha256(path.join(ctx.root,file)):upper()==digest,"Wrong WS-310 producer bytes: "..file)
    end
    local capture=import("tools.pipeline.domains.launch.capture",opt)
    local launcher=path.join(ctx.root,"tools/pipeline/domains/daybreak/launch.lua")
    local factory=compile(assert(io.readfile(launcher,{encoding="binary"})))
    local function encode(row) return json.encode(row,{pure=true,orderkeys=true}) end
    local function write(file,raw)
        assert(not os.exists(file),"Fixture output already exists")
        io.writefile(file,raw,{encoding="binary"})
    end
    local function digest(c) return c:rep(64) end
    local reached="Synthetic A boundary reached"
    local missed="fixed deadline capture does not cover the materialized anchor"

    local function exercise(name,first,last,kind,outcome)
        local workdir=path.join(work,name)
        assert(not os.exists(workdir));os.mkdir(workdir)
        local root=path.join(workdir,"stage-run")
        local stage=path.join(root,"stage")
        local cwd=path.join(stage,"movement");os.mkdir(cwd)
        local session=path.join(workdir,"connection-work/.data/tmp/connect-live-"..("a"):rep(32))
        os.mkdir(session)
        local trace=path.join(workdir,"Host.trace.jsonl")
        local authority=trace..".authority.jsonl"
        local hostdir=path.join(workdir,"Host");os.mkdir(hostdir)
        local stdout=path.join(hostdir,"stdout.log")
        local quit=path.join(session,"Host.quit")
        local endpoint="127.0.0.1:24061"
        local images={server=path.join(workdir,"host.image"),client=path.join(workdir,"client.image")}
        local incompatible=path.join(workdir,"incompatible.image")
        write(images.server,"synthetic server image")
        write(images.client,"synthetic client image")
        write(incompatible,"synthetic incompatible image")
        local function image_sha(file) return hash.sha256(file):upper() end
        local pins={Commit=("a"):rep(40),SourceSha256=digest("A"),ScenarioSha256=digest("B"),
            PlannerSha256=digest("C"),HookSha256=digest("D"),ProtocolSha256=digest("E"),
            StageManifestSha256=digest("F"),PrivateHelperSha256=digest("1"),
            RoleBuildSha256={client=digest("2"),server=digest("3")},
            ArtifactSha256={client=image_sha(images.client),server=image_sha(images.server),worker=digest("5"),module=digest("6")}}
        local provider={incompatible=incompatible,
            incompatible_binding={receiptSha256=digest("7"),sha256=pins.PrivateHelperSha256}}
        local launch_ctx={root=ctx.root,work_dir=workdir,launch_record={},host="windows",target="windows",
            host_arch="x86_64",target_arch="x86_64",can_execute=true,cancelled=function() return false end}
        local input={mode="Protocol",pins=pins,incompatible=image_sha(incompatible)}
        local verifies=0
        function input.verify() verifies=verifies+1 end
        if first then
            local review={SchemaVersion=1,Kind="SupervisedProtocolDeadlineCapture",Mode="Protocol",
                Role="Host",Attempt=1,StageRun=path.filename(root),Commit=pins.Commit,
                FirstTick=first,LastTick=last,MaxPoints=32,FirstAnchorOffset=61,LastAnchorOffset=63,
                TimeoutSeconds=30,SourceSha256=pins.SourceSha256,ScenarioSha256=pins.ScenarioSha256,
                PlannerSha256=pins.PlannerSha256,HookSha256=pins.HookSha256,ProtocolSha256=pins.ProtocolSha256,
                StageManifestSha256=pins.StageManifestSha256,PrivateHelperSha256=pins.PrivateHelperSha256,
                ServerSha256=pins.ArtifactSha256.server,ClientSha256=pins.ArtifactSha256.client,
                WorkerSha256=pins.ArtifactSha256.worker,ModuleSha256=pins.ArtifactSha256.module,
                ServerBuildSha256=pins.RoleBuildSha256.server,ClientBuildSha256=pins.RoleBuildSha256.client,
                IncompatibleSha256=input.incompatible,IncompatibleBuildSha256=provider.incompatible_binding.receiptSha256}
            local review_file=path.join(workdir,"review.json")
            write(review_file,encode(review))
            local selection=capture.protocol_deadline_selection(
                launch_ctx,data.read(review_file),data,pins,review.StageRun,input.incompatible,30)
            pins.ProtocolDeadlineSelection=selection
            pins.ProtocolDeadlineSelectionSha256=image_sha(review_file)
            local pins_file=path.join(workdir,"pins.json")
            write(pins_file,encode(pins))
            input.pinsSha256=image_sha(pins_file)
            input.deadlineCapture={selection=selection,reviewSha256=pins.ProtocolDeadlineSelectionSha256,
                pinsSha256=input.pinsSha256}
        end
        local clock,checks=1000,0
        local events,records,requests={},{},{}
        local obs=observations.open(launch_ctx,data,data)
        local function unexpected() assert(false,"Unexpected fixture operation") end
        local connection={directory=session}
        function connection.holding() return false end
        function connection.begin_start() end
        function connection.expect(role) events[#events+1]="request-"..role end
        function connection.register(row) assert(row.role=="Host");return true end
        function connection.issue(actor,attempt)
            assert(actor=="A" and attempt==1)
            return path.join(session,"synthetic.token"),"synthetic-issue"
        end
        local function private_role(_,_,file,helper)
            local role=file==images.server and "server" or file==images.client and "client"
            assert(role and helper==pins.PrivateHelperSha256)
            return {receiptSha256=pins.RoleBuildSha256[role],sha256=helper,envs={FIXTURE_PACKAGE=role}}
        end
        local frame_root=path.join(workdir,"frames");os.mkdir(frame_root)
        local occurrences,starts,stops=factory({
            assert=assert,type=type,tostring=tostring,pairs=pairs,ipairs=ipairs,math=math,table=table,
            path=path,json=json,import=import,hash=hash,pcall=pcall,ctx=launch_ctx,input=input,
            flags={mode="Protocol",bind=endpoint},
            deadline=50000,e={envs={}},pins=pins,core=data,opt=opt,stock=stock,provider=provider,
            records=records,requests=requests,captures={Host=100,A=101},run=9,run_root=root,stage=stage,
            images=images,connection=connection,obs=obs,role_image_hash=image_sha,
            session_order=order,finished={},wait_signal=unexpected,cutoff_observed=unexpected,
            build={private_role=private_role},frame_root=frame_root,
            observed_actor=function() return records.Host end,observed_host=function() return obs.commits[20] end,
            original_launch_attempt=function(role,attempt,pid,directory,native)
                assert(role=="Host" and attempt==1 and pid==700 and directory==hostdir and native=="fixture")
            end,
            path_guard=guard,
            os={getenvs=function() return {} end,getenv=function() end,exists=os.exists,isdir=os.isdir,
                islink=os.islink,isfile=os.isfile,mkdir=os.mkdir,mclock=function() return clock end,
                sleep=function(ms) clock=clock+ms end}
        })
        local header=encode({kind="authorityCapture",schemaVersion=1,runId=9,sessionId=9,process=100})
        local commit=encode({kind="laneCommit",sequence=1,tick=20,snapshotStatus="observed",snapshot={}})
        local worker=encode({kind=kind,sequence=2,workerPid=301,incarnation=1})
        local ops={stop=unexpected}
        function ops.start(role,attempt)
            events[#events+1]=role
            assert(attempt==1)
            local request=provider.request(role,attempt)
            if role=="A" then
                assert(request.envs[key]==nil and request.envs.FIXTURE_PACKAGE=="client")
                assert(request.argv[1]==images.client and request.argv[2]=="--join")
                assert(false,reached)
            end
            assert(role=="Host")
            assert(request.trace==trace and request.envs.WRECKSHOP_LIVE_TRACE==trace and request.quit==quit)
            assert(request.cwd==cwd and request.envs.FIXTURE_PACKAGE=="server")
            assert(#request.argv==5 and request.argv[1]==images.server and request.argv[2]=="--host" and
                request.argv[3]=="movement" and request.argv[4]==endpoint and request.argv[5]==session)
            write(path.join(hostdir,"running.json"),encode({schema=1,pid=700,capture="fixture"}))
            assert(provider.started(role,attempt,700,hostdir))
            assert(records.Host.authority==authority and records.Host.stdout==stdout)
            write(authority,header.."\n"..commit.."\n"..worker.."\n")
            local decoy=encode({kind="workerReady",sequence=2,workerPid=999,incarnation=1})
            write(trace,header.."\n"..commit.."\n"..decoy.."\n")
            write(stdout,"wreckshop server online\n")
        end
        function ops.barrier(role,signal)
            assert(role=="Host" and signal=="host-ready" and records.Host.latest_tick==nil)
            events[#events+1]=signal
        end
        function ops.check()
            checks=checks+1
            assert(checks<=1201,"Unexpected fixture polling")
        end
        local ok,reason=pcall(provider.execute,ops)
        assert(obs.close(),"Fixture readers did not close")
        assert(not ok and tostring(reason):find(outcome,1,true),name..": "..tostring(reason))
        local prefix="Host,request-Host,host-ready"
        assert(table.concat(events,",")==prefix..(outcome==reached and ",A,request-A" or ""))
        assert(records.Host.online.originalRef==stdout..":1")
        assert(obs.commits[20]==obs.journal[1] and obs.journal[1].originalRef==authority..":2")
        assert(obs.journal[1].originalRaw==commit and obs.journal[2].originalRaw==worker)
        assert(obs.journal[2].originalRef==authority..":3" and occurrences["999"]==nil and starts["999/1"]==nil)
        assert(starts["301/1"]==(kind=="workerReady" and obs.journal[2] or nil))
        local coverage=launch_ctx.launch_record.protocolDeadlineCoverage
        if kind=="workerShutdown" then
            assert(next(occurrences)==nil and stops["301/1"]==obs.journal[2])
            assert(provider.plan==nil and checks==1201 and coverage==nil and verifies==1)
        else
            assert(occurrences["301"]==authority..":3" and next(stops)==nil and checks==1)
            assert(provider.plan.AnchorSourceTick==20 and provider.plan.AnchorTick==2720)
        end
        if not first then
            assert(requests.Host.envs[key]==nil and coverage==nil and verifies==0)
            return
        end
        local wire=data.decode(assert(requests.Host.envs[key]),"synthetic Host wire")
        local expected={SchemaVersion=1,Kind="SupervisedProtocolDeadlineCapture",Mode="Protocol",
            Role="Host",Attempt=1,StageRun=path.filename(root),Run=9,Session=9,HostProcess=100,
            FirstTick=first,LastTick=last,MaxPoints=32,ServerSha256=pins.ArtifactSha256.server,
            SourceSha256=pins.SourceSha256,ScenarioSha256=pins.ScenarioSha256,HookSha256=pins.HookSha256,
            ReviewSha256=pins.ProtocolDeadlineSelectionSha256,PinsSha256=input.pinsSha256}
        for field,value in pairs(expected) do assert(wire[field]==value,"Changed Host wire field: "..field) end
        for field in pairs(wire) do assert(expected[field]~=nil,"Extra Host wire field: "..field) end
        if kind~="workerShutdown" then
            assert(verifies==2 and coverage.firstRequiredTick==2781 and coverage.lastRequiredTick==2783)
            assert(coverage.firstSelectedTick==first and coverage.lastSelectedTick==last)
            assert(coverage.status==(outcome==reached and "fixed-window-contains-materialized-anchor" or "unavailable"))
        end
    end

    exercise("ordinary",nil,nil,"worker",reached)
    exercise("both-edges",2781,2783,"worker",reached)
    exercise("first-edge",2781,2784,"workerReady",reached)
    exercise("last-edge",2780,2783,"worker",reached)
    exercise("first-miss",2782,2784,"worker",missed)
    exercise("last-miss",2780,2782,"worker",missed)
    exercise("shutdown-only",2781,2783,"workerShutdown","original Host tick/worker observation missing")
    return true
end
