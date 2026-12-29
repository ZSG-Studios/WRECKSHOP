-- Readback and independent witnesses are joined by native ordinals.
-- The paired public synthetic comparison does not assert live session acceptance.
local roleFor={Confirmations="A",Offers="A",Outcomes="A",ViewsA="A",ViewsB="B",CuesA="A",CuesB="B",WorkerReplies="Worker"}
local function verify_references(h,manifest,refs,streams)
    local total=0
    for name,rows in pairs(streams) do
        if name~="Publications" then
            total=total+1
            local source,ref=manifest.Sources[name],refs[name]
            local role=roleFor[name] or "Authority"
            assert(type(source)=="string" and #source<=128 and source:match("^[%w][%w_.%-]*$") and
                   h.matches(ref,{Run=manifest.Run,Session=manifest.Session,Process=manifest.Processes[role],Source=source}),
                   "independent source differs for "..name)
            if role=="Authority" then
                assert(h.matches(ref,{AuthorityCapture=manifest.AuthorityCapture,Complete=true,Dropped=0}),
                       "incomplete authority witness for "..name)
            end
            assert(type(ref.Sequences)=="table" and #ref.Sequences==#rows,"independent source count differs for "..name)
            local eligible={}
            for _,sequence in ipairs(ref.Sequences) do
                assert(h.integer(sequence) and not eligible[sequence],"duplicate independent ordinal in "..name)
                eligible[sequence]=true
            end
            for _,r in ipairs(rows) do
                assert(eligible[r.sequence],"unobserved or repeated source ordinal in "..name)
                eligible[r.sequence]=nil
            end
        end
    end
    assert(total==22 and h.count(manifest.Sources)==total and h.count(refs)==total+1,"independent stream inventory differs")
    local links=refs.Collected.CallbackLinks
    assert(h.count(links)==#streams.Collected,"independent Collect links incomplete")
    for _,r in ipairs(streams.Collected) do
        assert(links[h.decimal(r.sequence)]==r.callbackRef,"independent Collect callbackRef differs")
    end
end

function leg(p,x,m,refs,leg)
    local h=p.common
    local capture_id=p.live and h.capture_id or h.integer
    assert(x.Leg==leg and x.Profile==h.policy(leg).mode and x.Feature=="gameplay-trial" and x.ProtocolSchema==3,
        "incorrect selected gameplay profile")
    assert(h.integer(m.LauncherAnchor) and m.Anchor==m.LauncherAnchor+812 and m.FinalTick==m.Anchor+57 and
           x.SegmentAnchorTick==m.Anchor and (p.live and h.integer(m.Body) or m.Body==7) and
           m.FirstSequence==2,"wrong trial window or actor")
    for _,flag in ipairs({"NormalIdentitySetup","DeadlinesMet","TerminalComplete"}) do
        if x.Launcher[flag]~=true then return nil,leg.." missing reviewed launcher "..flag end
    end
    local distinct={}
    for _,role in ipairs({"Authority","Worker","A","B"}) do
        local digest=m.Originals[role]
        local pid=m.Processes[role]
        assert(capture_id(pid) and not distinct[pid] and type(digest)=="string" and #digest==64 and
            digest:match("^[0-9A-F]+$") and digest==refs.Originals[role] and
            h.matches(x.Origins[role],{Sha256=digest,Run=m.Run,Session=m.Session,Process=pid,Complete=true,Dropped=0}),
            "original identity or digest differs for "..role)
        distinct[pid]=true
    end
    assert(h.matches(x.Identity,{Run=m.Run,Session=m.Session,Host=m.Processes.Authority,Worker=m.Processes.Worker})
        and capture_id(m.Run) and capture_id(m.Session) and x.Origins.Authority.Capture==m.AuthorityCapture,
        "wrong trial capture binding")
    for _,role in ipairs({"A","B"}) do
        -- Missing expected keys would otherwise disappear from the Lua table.
        assert(capture_id(m.Epochs[role]) and capture_id(m.Players[role]) and capture_id(m.Peers[role]),
            "missing or invalid original recipient identity "..role)
        assert(h.matches(x["Client"..role],{Process=m.Processes[role],Epoch=m.Epochs[role],
           Player=m.Players[role],Peer=m.Peers[role]}),"wrong original recipient identity")
    end
    assert(m.Players.A~=m.Players.B and m.Peers.A~=m.Peers.B and m.Epochs.A~=m.Epochs.B and
           h.count(x.EligibilityByTarget)==5,"aliased participant or missing eligibility")
    local streams,reason=p.projection.read(p,x,refs.HostInputCollected.Sequences,true,m.Body)
    if not streams then return nil,reason end
    verify_references(h,m,refs,streams)
    return streams
end

function motion(h,x,streams,refs)
    local eligible,seen,byTick,selected={},{},{},{}
    local policy=h.policy(x.Leg)
    assert(#streams.AppliedMotion==#streams.Outcomes and #streams.Outcomes==#policy.survive and
        #refs.AppliedMotion.Sequences==#streams.AppliedMotion,"applied motion inventory differs")
    for _,seq in ipairs(refs.AppliedMotion.Sequences) do
        assert(h.integer(seq) and not eligible[seq],"duplicate independent applied motion ordinal")
        eligible[seq]=true
    end
    for _,r in ipairs(streams.Dispositions) do
        if r.disposition=="selected" then
            assert(not selected[r.inputSequence],"repeated selected disposition")
            selected[r.inputSequence]=streams.Collected[r.releaseOrdinal+1]
        end
    end
    for _,v in ipairs(streams.Outcomes) do
        assert(not byTick[v.tick],"multiple outcomes at one tick")
        byTick[v.tick]=v
    end
    for _,effect in ipairs(streams.AppliedMotion) do
        assert(eligible[effect.sequence],"unobserved or repeated effect ordinal")
        eligible[effect.sequence]=nil
        assert(h.integer(effect.requestId),"invalid request id")
        if seen[effect.requestId] then return x.Leg.." repeated applied motion request" end
        seen[effect.requestId]=true
        local outcome,collect=byTick[effect.tick],selected[effect.inputSequence]
        local native=x.AuthorityCapture[effect.collectedRef+1]
        local commit=x.AuthorityCapture[effect.commitRef+1]
        assert(outcome and collect and collect.callbackRef==effect.collectedRef and
            outcome.request==effect.requestId and outcome.input==effect.inputSequence and outcome.epoch==effect.epoch and
            native.kind=="host_input_collected" and commit.kind=="laneCommit" and native.sequence<commit.sequence and
            commit.sequence<effect.sequence and commit.tick==effect.tick and commit.requestId==effect.requestId,
            "applied motion lacks the exact selected callback and commit")
        assert(h.matches(effect,{player=native.player,peer=native.peer,epoch=native.epoch,action="right",
            inputSequence=native.inputSequence,targetTick=native.targetTick,collectOrdinal=native.collectOrdinal,
            beforeXMm=commit.beforeXMm,afterXMm=commit.afterXMm,bodyId=commit.snapshot.bodyId}) and
            commit.committedDirection==1 and effect.afterXMm-effect.beforeXMm==10,"wrong committed displacement")
    end
    return "pass"
end

function compare_ticks(p,x,streams)
    local h=p.common
    local expected,workers,requests={},{},{}
    for _,v in ipairs(streams.Outcomes) do
        assert(not requests[v.request],"repeated settled request")
        expected[v.tick],requests[v.request]=v.request,true
    end
    for _,v in ipairs(streams.WorkerReplies) do workers[v.requestTick]=v end
    local previous,revision=-100,nil
    local cue=streams.HostCues[1].tick
    for _,r in ipairs(streams.Authority) do
        local state=r.snapshot
        assert(r.beforeXMm==previous and r.afterXMm==state.positionMm[1],"authority displacement differs")
        if expected[r.tick] then
            local worker=workers[r.tick]
            assert(worker and worker.requestId==h.decimal(expected[r.tick]) and worker.direction==1 and
                r.requestId==expected[r.tick] and r.committedDirection==1,"missing movement request or worker response")
        else
            assert((r.requestId==p.json.null or r.requestId==p.json.purenull) and
                   (r.committedDirection==p.json.null or r.committedDirection==p.json.purenull),
                   "unexpected movement in an unscored tick")
        end
        if revision then
            local progress=previous~=r.afterXMm or r.tick==cue
            assert((progress and state.revision>revision) or (not progress and state.revision==revision),
                "authority revision mismatch")
        end
        previous,revision=r.afterXMm,state.revision
    end
end

function compare(p,docs,s)
    local h=p.common
    local m,r=docs.Manifest,docs.References
    assert(h.count(m)==2 and h.count(r)==2 and m.impaired.Run~=m.zero.Run and
        m.impaired.Session~=m.zero.Session and m.impaired.AuthorityCapture~=m.zero.AuthorityCapture,
        "require two independently bound gameplay legs")
    local result={}
    for _,legname in ipairs({"impaired","zero"}) do
        local x=docs[legname]
        local streams,reason=leg(p,x,m[legname],r[legname],legname)
        if not streams then return reason end
        local status=motion(h,x,streams,r[legname])
        if status~="pass" then return status end
        compare_ticks(p,x,streams)
        if legname=="impaired" and s.order then
            for index,terminal in ipairs(streams.Dispositions) do
                local c=streams.Collected[terminal.releaseOrdinal+1]
                local callback=x.AuthorityCapture[c.callbackRef+1]
                assert(terminal.releaseOrdinal==s.order[index] and terminal.dispositionTick==s.ticks[index] and
                    terminal.sequence==s.sequences[index] and c.sequence<terminal.sequence and
                    c.releaseOrdinal==terminal.releaseOrdinal and callback.kind=="host_input_collected",
                    "physical terminal order or independent Collect link differs")
            end
        end
        table.insert(result,{leg=legname,effects=#streams.AppliedMotion,samples=#streams.Authority,
            cue=streams.HostCues[1].tick,final=streams.Authority[#streams.Authority].tick})
    end
    assert(h.equal(result,s.pair),"paired effects, samples, cues or final ticks differ")
    return "pass",result
end
