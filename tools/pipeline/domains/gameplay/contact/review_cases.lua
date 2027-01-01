-- Offline unit controls only. These synthetic documents never claim live proof.
-- The normalizer is a code-only test double; its integration is not covered here.
local pcall=import("lib.lua.pcall",{anonymous=true})
local json=import("core.base.json",{anonymous=true})
local bytes=import("core.base.bytes",{anonymous=true})
local function encode(value) return json.encode(value) end
local function digest(raw) return hash.sha256(bytes.new(raw)):upper() end
local function fixture(ctx,work,data,clock)
    local root=path.join(work,"synthetic-originals")
    local f={root=root,docs={},reads={},normalizations=0}
    f.clock={closed=true, observationRef="start", token=17, domainRef="original",
        frequency=10000000, startCounter="100", endCounter="1000"}
    f.selection={WindowsInstance=17,QpcDomainRef="original"}
    f.closed={SharedScope={Platform="Windows",Clock="QPC",ObservationRef="start",
        WindowsInstance=17,DomainRef="original"},
        Inputs={Evidence={QpcOrder={Domain={DomainRef="original",Frequency=10000000}}}}}
    f.causal={baselineLower=120,bootstrap=200,offer=300,offerUpper=350}
    f.contact={Scope="windows-live-contact-denial",Status="public-observations-only",
        GuestVerdict="Missing-Daybreak",RunId="offline-contact-unit",SessionId=9,
        Sources={ReadEvidenceSha256=string.rep("A",64),SetupSha256=string.rep("B",64),
            CueCoverageSha256=string.rep("C",64)}}
    f.docs["launcher.json"]={runId=f.contact.RunId,sessionId=9}
    f.docs["contact-lifetime-sources.json"]={synthetic=true}
    f.docs["contact-clock/clock-start.json"]={synthetic=true}
    f.docs["contact-clock/clock-terminal.json"]={synthetic=true}
    for index,role in ipairs({"contact-clock","Host","A","B"}) do
        local birth=index==1 and "100" or tostring(index*100)
        local stop=index==1 and "1000" or tostring(1000-index*100)
        f.docs[role.."/running.json"]={pid=index,capture="synthetic-"..role}
        f.docs[role.."/exit.json"]={pid=index,capture="synthetic-"..role,birthId=birth,exitTime=stop}
        f.docs[role.."/terminal.json"]={pid=index}
        f.docs[role.."/supervisor.json"]={synthetic=true}
    end
    function f.finish()
        local original=data.array()
        f.files={}
        for name,value in pairs(f.docs) do
            local raw=encode(value)
            local sha=digest(raw)
            f.files[path.join(root,name)]={raw=raw,sha=sha}
            table.insert(original,{Path=name,Sha256=sha})
            if name=="launcher.json" then f.contact.Sources.LauncherSha256=sha end
        end
        local function clone(v) return data.decode(encode(v),"synthetic unit clone") end
        local observed={RunId=f.contact.RunId,SessionId=9,Sources=clone(f.contact.Sources),Originals=original}
        if f.change_observations then f.change_observations(observed) end
        local raw=encode(observed)
        f.observation=path.join(work,"synthetic-review.json")
        f.files[f.observation]={raw=raw,sha=digest(raw)}
        f.request={RunId=f.contact.RunId,SessionId=9,Sources=clone(f.contact.Sources),
            LogDirectory=path.join(root,"logs"),Observations={Path=f.observation,Sha256=digest(raw)}}
        f.src={pin=function(v) return type(v)=="string" and #v==64 and v:match("^[A-F0-9]+$")~=nil end}
        function f.src.read(file,sha,header,limit)
            local value=assert(f.files[file],"unit source missing")
            f.reads[file]=(f.reads[file] or 0)+1
            assert(not (f.changed==file and f.reads[file]>1),"unit changed source")
            assert(value.sha==sha and digest(value.raw)==sha,"unit source pin differs")
            assert(header==false and #value.raw<=limit,"unit read contract differs")
            return value.raw,sha
        end
        function f.normalize(got,flags,directory,src,codec,dir)
            assert(got==f.ctx and directory==root and src==f.src and codec==data and dir==f.dir,
                "unit normalization arguments differ")
            assert(flags["log-directory"]==f.request.LogDirectory,"unit normalization logs differ")
            local count=0;for _ in pairs(flags) do count=count+1 end
            assert(count==1,"unit normalization gained input")
            f.normalizations=f.normalizations+1
            clock.bind({contactClock=f.clock},f.selection,f.closed,f.causal)
            local result=clone(f.contact)
            if f.changed_projection then result.Status="unit-mismatch" end
            return result
        end
        f.ctx={root=ctx.root,cancelled=function() return false end}
        f.dir=path.join(ctx.root,"tools/pipeline/domains/gameplay")
    end
    return f
end
function check(ctx,spec,work)
    local data=import("tools.pipeline.core.data",{rootdir=ctx.root,anonymous=true})
    local review=import("tools.pipeline.domains.gameplay.contact.review",{rootdir=ctx.root,anonymous=true})
    local clock=import("tools.pipeline.domains.launch.contact_clock",{rootdir=ctx.root,anonymous=true})
    local controls={
        {"missing-clock-start","Missing independently retained original contact-clock/clock-start.json",
            function(f) f.docs["contact-clock/clock-start.json"]=nil end},
        {"missing-clock-terminal","Missing independently retained original contact-clock/clock-terminal.json",
            function(f) f.docs["contact-clock/clock-terminal.json"]=nil end},
        {"participant-born-at-clock-start","Original participant outside observed shared lifetime",
            function(f) f.docs["Host/exit.json"].birthId="100" end},
        {"participant-exits-at-clock-end","Original participant outside observed shared lifetime",
            function(f) f.docs["B/exit.json"].exitTime="1000" end},
        {"participant-reversed","Original participant outside observed shared lifetime",
            function(f) f.docs["A/exit.json"].exitTime="299" end},
        {"participant-disjoint-from-clock","Original participant outside observed shared lifetime",
            function(f) f.docs["B/exit.json"].birthId="1001"; f.docs["B/exit.json"].exitTime="1100" end},
        {"different-qpc-domain","Contact scope differs from the original native observation",
            function(f) f.closed.Inputs.Evidence.QpcOrder.Domain.DomainRef="unrelated" end},
        {"qpc-window-before-presenter","Contact presenter ordering outside the observed QPC interval",
            function(f) f.clock.startCounter="10"; f.clock.endCounter="110" end},
        {"qpc-window-after-presenter","Contact presenter ordering outside the observed QPC interval",
            function(f) f.clock.startCounter="400" end},
        {"offer-before-bootstrap","Contact presenter ordering outside the observed QPC interval",
            function(f) f.causal.offer=190 end},
        {"positive",nil},
        {"crossed-run","Different independent contact review",nil,function(f) f.request.RunId="other" end},
        {"crossed-session","Different independent contact review",nil,function(f) f.request.SessionId=10 end},
        {"crossed-pin","Different independently retained contact value",nil,function(f) f.request.Sources.SetupSha256=string.rep("D",64) end},
        {"missing-pin","Missing independent original contact pin",function(f) f.contact.Sources.ReadEvidenceSha256=nil end},
        {"missing-review","Missing independent observation document",nil,function(f) f.request.Observations=nil end},
        {"crossed-review-run","Different independent observation identity",function(f) f.change_observations=function(o) o.RunId="other" end end},
        {"crossed-review-pin","Different independently retained contact value",function(f) f.change_observations=function(o) o.Sources.SetupSha256=string.rep("D",64) end end},
        {"escaping-source","Escaping independent source",function(f) f.change_observations=function(o) table.insert(o.Originals,{Path="../escape",Sha256=string.rep("A",64)}) end end},
        {"duplicate-source","Repeated independent source",function(f) f.change_observations=function(o) table.insert(o.Originals,o.Originals[1]) end end},
        {"missing-endpoint","Missing independently retained original Host/exit.json",function(f) f.docs["Host/exit.json"]=nil end},
        {"crossed-launcher","Different original launcher",function(f) f.docs["launcher.json"].sessionId=10 end},
        {"observer-start-pid","Missing continuous original observer lifetime",function(f) f.docs["contact-clock/running.json"].pid=99 end},
        {"observer-capture","Missing continuous original observer lifetime",function(f) f.docs["contact-clock/running.json"].capture="different-capture" end},
        {"observer-terminal-pid","Missing continuous original observer lifetime",function(f) f.docs["contact-clock/terminal.json"].pid=99 end},
        {"participant-start-pid","Original participant outside observed shared lifetime",function(f) f.docs["A/running.json"].pid=99 end},
        {"participant-capture","Original participant outside observed shared lifetime",function(f) f.docs["A/running.json"].capture="different-capture" end},
        {"participant-terminal-pid","Original participant outside observed shared lifetime",function(f) f.docs["B/terminal.json"].pid=99 end},
        {"observer-reversed","Missing continuous original observer lifetime",function(f) f.docs["contact-clock/exit.json"].exitTime="99" end},
        {"participant-outside","Original participant outside observed shared lifetime",function(f) f.docs["Host/exit.json"].birthId="99" end},
        {"timestamp-overflow","Missing original native lifetime timestamp",function(f) f.docs["Host/exit.json"].birthId="18446744073709551616" end},
        {"normalization-mismatch","Different independently retained contact value",function(f) f.changed_projection=true end},
        {"changed-reread","unit changed source",nil,function(f) f.changed=path.join(f.root,"Host/exit.json") end},
        {"changed-terminal-reread","unit changed source",nil,function(f) f.changed=path.join(f.root,"B/terminal.json") end},
        {"default-reader-is-fixed","unit source missing",nil,function(f)
            f.default_reader=true
            f.request.NormalizeReader="synthetic-attempt-to-skip-originals"
        end},
    }
    assert(spec.id=="contact-review" and spec.controls==#controls and spec.expected=="pass" and
        spec.scope=="offline-synthetic-unit-only; normalization-integration-not-covered",
        "contact review unit inventory differs")
    for _,control in ipairs(controls) do
        local f=fixture(ctx,work,data,clock)
        if control[3] then control[3](f) end
        f.finish()
        if control[4] then control[4](f) end
        local reader=f.normalize
        if f.default_reader then reader=nil end
        local ok,result=pcall(review.verify,f.ctx,f.request,f.contact,f.root,f.src,data,f.dir,reader)
        if control[2] then
            assert(not ok and tostring(result):find(control[2],1,true),"Wrong contact unit refusal: "..control[1])
            if f.default_reader then assert(f.normalizations==0,"Request selected the unit reader") end
        else
            assert(ok and result.Result=="pass" and result.Scope==f.contact.Scope and
                result.RunId==f.contact.RunId and result.SessionId==9 and
                result.EvidenceSha256==f.request.Observations.Sha256 and
                result.GuestVerdict=="Missing-Daybreak" and f.normalizations==1,
                "Missing positive contact unit result")
            for file in pairs(f.files) do assert(f.reads[file]==2,"Missing independent reread") end
        end
    end
    return {result="pass",unit="contact-review",controls=#controls,
        scope="offline-synthetic-unit-only; normalization-integration-not-covered"}
end
