-- WS-099: the product reader accepts the captured Host's application header and
-- refuses a foreign one. Only viewer_review.settings decides each verdict.
local pcall = import("lib.lua.pcall",{anonymous=true})

function check(ctx,row,spec,work)
    assert(ctx.name=="gameplay-full-plan" and row.id=="foreign-full-application-header" and spec.expect=="pass")
    local domains = path.join(ctx.root,"tools/pipeline/domains/gameplay")
    local data = import("data",{rootdir=path.join(ctx.root,"tools/pipeline/core"),anonymous=true})
    local src = import("session.sources",{rootdir=domains,anonymous=true})
    local reader = import("session.viewer_review",{rootdir=domains,anonymous=true})
    local json = import("core.base.json",{anonymous=true})
    local request, scenario = string.rep("A",64), string.rep("B",64)

    -- A fresh view for each call, so one copy's change cannot reach another.
    local function view()
        local b = {Player=2,Peer=3,Epoch=1,AdmissionSequence=20,AdmissionTick=400,
            BaselineTick=410,BaselinePublication=25}
        local base = {sequence=10,tick=300}
        local function fences() return data.array({4250,4330,4410}) end
        local function triggers() return data.array({4240,4320,4400}) end
        local function settings()
            return {run="9",session="9",host=100,viewer_b=b.Player,anchor=3000,
                fences=fences(),trigger_ticks=triggers()}
        end
        local requests = {}
        for i,wake in ipairs(triggers()) do requests[i] = {WakeTick=wake,BeforeTick=fences()[i]} end
        return {data=data,src=src,null=json.purenull,session=9,sessionText="9",host=100,anchor=3000,
            roles={B=b},base=base,requests=requests,decisions={{sequence=100}},applied={{sequence=101}},
            app={
                Request={schemaVersion=1,mode="Full",scenarioSha256=scenario,expected=settings(),
                    admission={sequence=b.AdmissionSequence,tick=b.AdmissionTick,player=b.Player,
                        peer=b.Peer,epoch=b.Epoch},
                    anchorSource={sequence=base.sequence,tick=base.tick},anchorLeadTicks=2700},
                RequestSha256=request,ScenarioSha256=scenario,
                AuthorityHeader={kind="authorityCapture",schemaVersion=1,runId=9,sessionId=9,process=100},
                Event={kind="fullDisplaySettingsApplication",requestSha256=request,scenarioSha256=scenario,
                    status="accepted",admissionSequence=b.AdmissionSequence,anchorSourceSequence=base.sequence,
                    accepted=settings(),sequence=50,tick=500}},
            settings={result="accepted",sequence=50,tick=500,admissionSequence=b.AdmissionSequence,
                anchorSourceSequence=base.sequence,sourceSha256=request,scenarioSha256=scenario,
                viewer=b.Player,anchorTick=3000,bPeer=b.Peer,bEpoch=b.Epoch,
                fences=fences(),triggerTicks=triggers()}}
    end

    local right = view()
    local accepted = reader.settings(right)
    assert(accepted.Native==right.settings and accepted.Event==right.app.Event
        and accepted.Accepted==right.app.Event.accepted,"product refused the captured Host header")

    for _,change in ipairs({{"runId",10},{"sessionId",10},{"process",101},{"kind","authorityJournal"}}) do
        local foreign = view()
        foreign.app.AuthorityHeader[change[1]] = change[2]
        local ok,why = pcall(reader.settings,foreign)
        assert(not ok and tostring(why):find("foreign Full application header",1,true),
            "product did not refuse a wrong " .. change[1] .. ": " .. tostring(why))
    end
    return true
end
