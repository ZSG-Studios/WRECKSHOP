local pcall = import("lib.lua.pcall",{anonymous=true})
local json = import("core.base.json",{anonymous=true})

function check(ctx,row,spec,work)
    assert(row.id == "contact-host-revalidation" and spec.id == row.id,"Wrong contact fixture")
    local opts = {rootdir=ctx.root,anonymous=true}
    local contact = import("tools.pipeline.domains.launch.contact",opts)
    local core = import("tools.pipeline.core.data",opts)
    local plan = import("tools.pipeline.domains.gameplay.contact.plan",opts)
    local sources = import("tools.pipeline.domains.gameplay.session.sources",opts)
    local vector = plan.vector()
    local state = contact.selected(vector.originalSha256,core)
    local selection = {Mode="ContactDenial",Addon="movement-rust",RunId="synthetic-91",Run=91,
        Session=92,HostProcess=19,PlayerA=1,PlayerB=2,WindowsInstance=99,StartupRef="setup",
        OwnerReleaseRef="owner",SlotReviewRef="slot-review",QpcDomainRef="domain",VectorSha256=vector.originalSha256}
    local authorityPath = path.join(work,"Host.trace.jsonl.authority.jsonl")
    local anchor = {RunId=selection.RunId,Run=91,Session=92,HostProcess=19,ObservedTick=697,
        AnchorTick=1000,HostObservationRef=authorityPath..":2"}
    local function write(file,raw)
        io.writefile(file,raw,{encoding="binary"})
        return {Path=file,Sha256=sources.digest(raw)}
    end
    local function document(file,value)
        return write(file,json.encode(value,{pure=true}).."\n")
    end
    local function stream(file,rows)
        local lines = {}
        for i,value in ipairs(rows) do lines[i] = json.encode(value,{pure=true}).."\n" end
        return write(file,table.concat(lines))
    end
    local function proof(name,role,ref)
        return {name=name,role=role,contact=ref,sha256=ref.Sha256}
    end
    local hostPath = path.join(work,"contact-host-ready.json")
    local hostDocument = {Selection=selection,Anchor=anchor}
    local host = document(hostPath,hostDocument)
    local originalHostBytes = io.readfile(hostPath,{encoding="binary"})
    contact.barrier(state,proof("host-ready","Host",host),work)

    local script = state.scenario.Plan.ClientA
    local scriptRef = write(path.join(work,"contact-A.txt"),script.Bytes)
    contact.request(state,"A",1,scriptRef.Path,{ScriptSha256=scriptRef.Sha256})
    local authority = stream(authorityPath,{
        {kind="authorityCapture",schemaVersion=1,runId=91,sessionId=92,process=19},
        {kind="laneCommit",sequence=1,tick=697,snapshotStatus="observed"},
        {kind="gamePlayerSlot",sequence=2,peer=21,player=1,tick=698,epoch=1,slot=1,remoteId=23}
    })
    local function capture(file,run,session,hostProcess)
        return stream(path.join(work,file),{
            {kind="capture",schemaVersion=1,role="client",runId=run,sessionId=session,process=31},
            {kind="gameScriptLoaded",sequence=1,elapsedNs=1,hostProcess=hostProcess,sha256=scriptRef.Sha256},
            {kind="gamePeerConnected",sequence=2,elapsedNs=2,localId=23,localEntity=24}
        })
    end
    local assignment = {RunId=selection.RunId,Participant="A:1",Slot=1,Player=1,Process=31,
        SlotReviewRef=selection.SlotReviewRef,SlotWitnessRef="slot-witness",ScriptSha256=scriptRef.Sha256}
    local registration = {RunId=assignment.RunId,Participant=assignment.Participant,Player=assignment.Player,
        Process=assignment.Process,SlotReviewRef=assignment.SlotReviewRef,SlotWitnessRef=assignment.SlotWitnessRef,
        ScriptSha256=assignment.ScriptSha256,Peer=21,Epoch=1,SlotTick=698,SlotSequence=2,
        ClientCaptureRef="capture-a",ConnectedRef="connected-a",ConnectedSequence=2,
        ConnectedElapsedNs=2,ConnectedLocalId=23,ConnectedLocalEntity=24}
    local original = {Authority=authority,Script=scriptRef,Registration=registration,OriginalA=assignment,
        Capture=capture("contact-A.jsonl",91,92,19)}
    local openingPath = path.join(work,"contact-opening.json")
    local function open(value)
        return proof("contact-a-owned","A",document(openingPath,value))
    end
    local retainedHost,scenario = state.host,state.scenario
    local function refuses(input,message)
        local opening,passive = state.opening,state.passive
        local ok,why = pcall(contact.barrier,state,input,work)
        assert(not ok and tostring(why):find(message,1,true),"Wrong assignment refusal: "..tostring(why))
        assert(state.host == retainedHost and state.host.Path == host.Path and state.host.Sha256 == host.Sha256
            and state.scenario == scenario and state.opening == opening and state.passive == passive,
            "Refusal changed retained assignment state")
    end

    local originalCapture = original.Capture
    original.Capture = capture("crossed-A.jsonl",191,192,119)
    refuses(open(original),"foreign original ContactDenial client")
    original.Capture = originalCapture
    local opening = open(original)

    selection.Run = "91"
    document(hostPath,hostDocument)
    refuses(opening,"gameplay evidence differs from independent pin")
    write(hostPath,originalHostBytes)
    write(scriptRef.Path,"X"..script.Bytes:sub(2))
    refuses(opening,"gameplay evidence differs from independent pin")
    write(scriptRef.Path,script.Bytes)

    contact.barrier(state,opening,work)
    local _,offers = script.Bytes:gsub("\n","")
    assert(offers == 12 and state.passive.Role == "B" and state.passive.Slot == 2
        and state.passive.Script == json.purenull and state.opening.Sha256 == opening.sha256,
        "Original assignment did not admit passive B with the authored script")
    contact.request(state,"B",1)
    refuses(opening,"Original A ownership required before B")
    return {result="pass",unit=row.id,positive=1,refusals=4,offers=offers}
end
