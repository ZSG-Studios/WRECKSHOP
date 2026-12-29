-- Public ContactDenial projection only. Use the same session.identity codec for
-- the pending closure, independent references and every native observation.
local opts = {rootdir=path.join(os.scriptdir(),"../gameplay"),anonymous=true}
local src = import("session.sources",opts)
local ids = import("session.identity",opts)
local plan = import("contact.plan",opts)
local null = import("core.base.json",{anonymous=true}).purenull

local function original(ref)
    assert(src.pin(ref.Sha256),"Missing original ContactDenial source pin")
    local raw = src.read(ref.Path,ref.Sha256,false,67108864)
    assert(raw:sub(-1) == "\n","Incomplete original ContactDenial source")
    return raw
end

local function capture(data,entry,selection,slot,script)
    local r = entry.Registration
    local rows = src.rows(original(entry.Capture),data)
    local header,footer = rows[1],rows[#rows]
    assert(header.kind == "capture" and header.role == "client" and header.runId == selection.Run and
        header.sessionId == selection.Session and header.process == r.Process and footer.kind == "end" and
        footer.attempted == #rows-2 and footer.written == footer.attempted and footer.droppedRecords == 0,
        "Missing closed original ContactDenial client capture")
    local connected,loaded
    for i=2,#rows-1 do
        local row = rows[i]
        assert(row.sequence == i-1,"ContactDenial client capture sequence differs")
        if row.kind == "gamePeerConnected" then
            assert(not connected and row.sequence == r.ConnectedSequence and row.localId == slot.remoteId and
                row.localId == r.ConnectedLocalId and row.localEntity == r.ConnectedLocalEntity and
                row.elapsedNs == r.ConnectedElapsedNs,"ContactDenial peer differs from the original slot")
            connected = row
        elseif row.kind == "gameScriptLoaded" then
            assert(script and not loaded and not connected and row.hostProcess == selection.HostProcess and
                row.sha256 == script.Sha256 and r.ScriptSha256 == row.sha256,"ContactDenial script load differs")
            loaded = row
        end
    end
    assert(connected and (not script or loaded),"Missing original ContactDenial connection or script load")
    return footer
end

local function presenter(data,lines)
    local receipt,line
    for i,raw in ipairs(lines) do
        if raw:find("client_d29_presenter_v1",1,true) == 1 then
            local body = raw:match("^client_d29_presenter_v1 (.+)$")
            assert(not receipt and body,"Duplicate or invalid original presenter line")
            local emitted = data.decode(body,"ContactDenial presenter")
            assert(emitted.result.Ok == null and data.is_object(emitted.receipt),"Missing successful presenter return")
            receipt,line = emitted.receipt,i
        end
    end
    assert(receipt and src.positive(receipt.frequency) and receipt.additional_baselines == 0,
        "Missing original ContactDenial presenter sample")
    return receipt,line
end

local function client(data,closed,scenario,journal,f,role)
    local entry,sel = closed[role],scenario.Selection
    local r,retained = entry.Registration,closed.Baselines[role]
    local slot = journal.rows[r.SlotSequence]
    assert(slot and slot.kind == "gamePlayerSlot" and slot.tick == r.SlotTick and slot.player == r.Player and
        slot.peer == r.Peer and slot.epoch == r.Epoch and r.Player == sel["Player"..role] and
        r.Participant == role..":1" and r.RunId == sel.RunId and r.SlotReviewRef == sel.SlotReviewRef,
        "ContactDenial registration differs from the original Host slot")
    local footer = capture(data,entry,sel,slot,role == "A" and closed.Script)
    local lines = src.lines(original(entry.Log))
    local c = src.client(lines,data)
    local base,stream = c.baseline,r.ClientCaptureRef
    local ref = entry.Log.Path..":"..base.line
    assert(retained.baseline == true and retained.line == base.line and retained.originalRef == ref and
        retained.originalRaw == lines[base.line] and retained.process == r.Process and retained.tick == base.tick and
        (retained.epoch == base.epoch or retained.epoch == ids.decimal(base.epoch)) and base.epoch == slot.epoch and
        base.tick >= slot.tick and base.tick <= scenario.Plan.FirstOfferTick and #c.cues == 1,
        "Missing eligible original ContactDenial baseline or unique cue")
    local binding,e = f.Binding,f.Evidence
    assert(base.bodyId == binding.BodyId,"ContactDenial baseline belongs to another body")
    binding.Roles[role] = {Role=role,Attempt=1,Process=r.Process,Peer=slot.peer,Player=slot.player,
        Epoch=slot.epoch,BaselineTick=base.tick}
    f.Baselines[#f.Baselines+1] = {Participant=r.Participant,RunId=r.RunId,Original=true,Eligible=true,
        Process=r.Process,Epoch=base.epoch,Tick=base.tick,BodyId=ids.decimal(base.bodyId),Line=base.line,SourceRef=ref}
    local coordinates = {SourceRef=stream,Process=r.Process,Epoch=base.epoch,BaselineRef=ref,
        BaselineLine=base.line,CueLine=c.cues[1].line}
    e.OriginalLines[role] = coordinates

    -- Retain pointers only. presenter.native reads the actual counters and
    -- lifecycle.closed joins the independently observed Windows scope.
    local receipt,line = presenter(data,lines)
    local domain = e.QpcOrder.Domain
    assert(receipt.binding.role == role and receipt.baseline.epoch == base.epoch and
        (not domain.Frequency or domain.Frequency == receipt.frequency),"Different presenter or QPC clock")
    domain.Frequency = receipt.frequency
    local function sample(field,row)
        assert(data.is_object(receipt[field].counter),"Missing original presenter counter")
        return {DomainRef=domain.DomainRef,StreamRef=stream,Line=row.line,RecordRef=entry.Log.Path..":"..row.line,
            SampleRef=entry.Log.Path..":"..line.."#/receipt/"..field.."/counter"}
    end
    local card = {SlotReviewRef=r.SlotReviewRef,SlotWitnessRef=r.SlotWitnessRef,Slot=slot.slot,
        Player=slot.player,Participant=r.Participant,StreamRef=stream,Complete=footer.written == footer.attempted,
        Lost=footer.droppedRecords,ObservedInputCount=#c.inputs,Baseline=sample("baseline",base)}
    e.QpcOrder[role] = card
    if role == "A" then
        local offer = assert(c.inputs[1],"Missing original ContactDenial first offer")
        assert(data.is_object(receipt.first_offer),"Missing original pre-offer counter")
        card.FirstOffer = sample("first_offer",offer)
        coordinates.FirstOffer = {RecordRef=card.FirstOffer.RecordRef,StreamRef=stream,Process=r.Process,
            Epoch=offer.epoch,Line=offer.line,Sequence=offer.sequence,ConfirmedTick=offer.confirmedTick,
            TargetTick=offer.targetTick,Action=offer.action}
    else
        assert(#c.inputs == 0 and receipt.first_offer == null,"Passive ContactDenial client offered input")
    end
end

-- project(data, closed, external) -> Inputs for contact.live.review.
-- closed is the decoded contact-closed-pending.json. external is the independently
-- retained encounter Evidence. A lane transition is never proof of a guest read.
function project(data,closed,external)
    local sel,anchor = closed.Selection,closed.Anchor
    local scenario,why = plan.caller(sel,anchor)
    assert(scenario,why)
    local script = original(closed.Script)
    assert(script == scenario.Plan.ClientA.Bytes and closed.Script.Sha256 == scenario.Plan.ClientA.Sha256,
        "Different authored ContactDenial script")
    local journal = src.journal(original(closed.Authority),data,sel.Session,sel.HostProcess,true,sel.Run)
    local observed = assert(journal.commits[anchor.ObservedTick],"Missing observed ContactDenial anchor")
    assert(anchor.HostObservationRef == closed.Authority.Path..":"..(observed.sequence+1),
        "Different original ContactDenial anchor line")
    local t = anchor.AnchorTick
    local denied,restored = journal.commits[t+63],journal.commits[t+102]
    assert(denied and restored and denied.began == true and restored.began == true and
        denied.snapshot.bodyId == restored.snapshot.bodyId,"Missing original ContactDenial begin pair")
    local binding = {Run=sel.Run,Session=sel.Session,HostProcess=sel.HostProcess,AnchorTick=t,
        BodyId=denied.snapshot.bodyId,Roles={}}
    local e = {RunId=sel.RunId,Run=sel.Run,Session=sel.Session,HostProcess=sel.HostProcess,AnchorTick=t,
        BodyId=binding.BodyId,HostObservationRef=anchor.HostObservationRef,SlotReviewRef=sel.SlotReviewRef,
        DeniedBeginRef="authority:"..denied.sequence,RestoredBeginRef="authority:"..restored.sequence,
        OriginalLines={},BaselineOrderRef=sel.QpcDomainRef,QpcOrder={Domain={Platform="Windows",Clock="QPC",
            DomainRef=sel.QpcDomainRef,RunId=sel.RunId,Run=sel.Run,Session=sel.Session,HostProcess=sel.HostProcess}}}
    local f = {Anchor=anchor,Binding=binding,Evidence=e,Baselines=data.array(),
        Scripts=data.array({{Participant=scenario.Plan.ClientA.Participant,Bytes=script,Sha256=closed.Script.Sha256}})}
    client(data,closed,scenario,journal,f,"A")
    client(data,closed,scenario,journal,f,"B")
    binding.Role,binding.Player = closed.A.Registration.Participant,binding.Roles.A.Player
    assert(data.is_object(external),"Missing independent ContactDenial read and cue references")
    for _,key in ipairs({"RunId","Run","Session","HostProcess","HostObservationRef","AnchorTick","BodyId",
                         "DeniedBeginRef","RestoredBeginRef"}) do
        assert(external[key] == e[key],"Different original ContactDenial evidence at "..key)
    end
    for _,key in ipairs({"DeniedReadRef","RestoredReadRef","CueCoverageRef"}) do
        assert(type(external[key]) == "string" and external[key]:find("%S"),"Missing external "..key)
        e[key] = external[key]
    end
    assert(e.DeniedReadRef ~= e.RestoredReadRef,"ContactDenial read references must be distinct")
    return f
end
