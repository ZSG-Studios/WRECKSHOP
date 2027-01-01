local null=import("core.base.json",{anonymous=true}).purenull
local function one(rows,match)
    local result;for _,row in pairs(rows) do if match(row) then assert(not result,"ambiguous original protocol occurrence");result=row end end
    return result
end
local function scalar(row,obs) return row~=nil and row~=null and obs.decimal(row) or nil end
function refusal(obs,candidate,before,normal,diagnostic,by_tick)
    local row=one(obs.journal,function(r) return r.kind=="protocolRefused" end)
    if not row then return end
    assert(candidate.issuedEvidenceId and row.evidenceId==candidate.issuedEvidenceId and row.reason=="protocol-mismatch" and
        row.expectedProjectSha256==normal and row.observedProjectSha256==diagnostic and normal~=diagnostic and
        row.tick>before.tick and row.tick<by_tick,"native protocol refusal does not match original candidate/window/schema")
    return row
end
local function same(state,sample,obs)
    if not state or state==null or scalar(state.bodyId,obs)~=sample.bodyId or scalar(state.owner,obs)~=sample.owner or
        scalar(state.revision,obs)~=sample.revision or state.contacts~=sample.contacts or #state.positionMm~=3 then return false end
    for i=1,3 do if state.positionMm[i]~=sample.positionMm[i] then return false end end
    return true
end
function verify(plan,records,phases,obs,normal,diagnostic)
    local r=assert(phases["protocol-refusal"])
    local before,after,baseline=assert(phases["a-exit"]),assert(phases["protocol-a-after"]),assert(phases["b-first-join"])
    assert(records.Incompatible.attempt==1 and records.B.attempt==2 and records.A.attempt==1 and
        records.Incompatible.issuedEvidenceId==r.evidenceId and r.expectedProjectSha256==normal and r.observedProjectSha256==diagnostic,
        "original protocol role/schema binding differs")
    assert(before.tick<r.tick and after.tick>r.tick and baseline.tick>=after.tick and not before.baseline and not after.baseline and
        baseline.baseline and after.line>before.line and baseline.epoch~=before.epoch,"original protocol continuity bracket differs")
    local ar,br=assert(obs.client_rows(records.A,true)),assert(obs.client_rows(records.B,true))
    local abase=one(ar,function(s) return s.baseline end);local bbase=one(br,function(s) return s.baseline end)
    assert(abase and abase==ar[1] and bbase==br[1] and bbase==baseline,"original protocol first baseline differs")
    local entry=assert(phases["a-entry"],"original Protocol A entry phase missing")
    local dwell=assert(phases["a-held-inside"],"original Protocol A dwell phase missing")
    assert(phases["a-baseline"]==abase and abase.tick<entry.tick and entry.tick<dwell.tick and dwell.tick<before.tick and
        abase.line<entry.line and entry.line<dwell.line and dwell.line<before.line,
        "original Protocol A checkpoint order differs")
    for _,sample in ipairs({entry,dwell,before,after}) do
        assert(one(ar,function(row) return row.tick==sample.tick end)==sample,
            "original Protocol A checkpoint source differs")
    end
    local a_at_b=assert(one(ar,function(s) return s.tick==baseline.tick end),"original A continuity at B baseline missing")
    assert(a_at_b.line>=after.line,"original A continuity source order differs")
    for _,sample in ipairs(ar) do
        assert(sample.epoch==before.epoch and sample.process==records.A.identity,"original Protocol A source identity differs")
    end
    for _,sample in ipairs(br) do
        assert(sample.epoch==baseline.epoch and sample.process==records.B.identity,"original Protocol B source identity differs")
    end
    obs.read_lines(records.Incompatible.stdout,function() end,true)
    local candidate=io.readfile(records.Incompatible.stdout,{encoding="binary"})
    for line in candidate:gmatch("([^\n]*)\n") do assert(not line:match("^client_observation ") and not line:match("^client_cue "),"incompatible client entered ordinary game state") end
    local admissions=0;for _ in pairs(obs.admissions) do admissions=admissions+1 end
    local a,b=assert(obs.admissions[before.epoch]),assert(obs.admissions[baseline.epoch])
    assert(admissions==2 and obs.decimal(a.peer)~=obs.decimal(b.peer) and a.sequence<r.sequence and b.sequence>r.sequence,
        "protocol refusal has an unexpected game admission")
    local function authored(name,sample,role)
        local expected=assert(plan.Expected[name],"original Protocol authored checkpoint missing: "..name)
        if expected.Attempt then
            assert(expected.Attempt==string.format("%s:%.0f",role,records[role].attempt),
                "original Protocol authored attempt differs: "..name)
        end
        local owner
        if expected.Owner=="A" then
            owner=obs.decimal(a.player)
        else
            assert(expected.Owner=="none","unknown Protocol authored owner: "..name)
        end
        assert(sample.positionMm[1]==expected.Xmm and sample.contacts==expected.Hits and sample.owner==owner,
            "original Protocol authored checkpoint differs: "..name)
    end
    authored("a-baseline",abase,"A")
    authored("a-entry",entry,"A")
    authored("a-held-inside",dwell,"A")
    authored("a-exit",before,"A")
    authored("b-first-join",baseline,"B")
    for _,pair in ipairs({{abase,a},{entry,a},{dwell,a},{before,a},{after,a},{a_at_b,a},{baseline,b}}) do
        local sample,admission=pair[1],pair[2]
        local commit=assert(obs.commits[sample.tick])
        local published=assert(one(obs.journal,function(row)
            return row.kind=="publishState" and obs.decimal(row.epoch)==sample.epoch and obs.decimal(row.peer)==obs.decimal(admission.peer) and row.tick==sample.tick
        end),"original protocol recipient publication missing")
        assert(sample.bodyId==before.bodyId and same(commit.snapshot,sample,obs) and same(published.state,sample,obs) and
            published.sequence>admission.sequence,"original protocol Host/publication/client state differs")
    end
    assert(same(obs.commits[before.tick].snapshot,after,obs) and obs.commits[before.tick].sequence<r.sequence and
        obs.commits[after.tick].sequence>r.sequence,"protocol refusal changed ordinary A state or bracket")
    local raw=io.readfile(records.B.stdout,{encoding="binary"});local n=0
    for line in raw:gmatch("([^\n]*)\n") do
        n=n+1;if line:match("^client_cue ") then
            local f=obs.fields(line);assert(f.epoch==baseline.epoch and tonumber(f.tick)>=baseline.tick and n>=baseline.line,"ordinary B received an historical or unbound cue")
        end
    end
    return {status="original-protocol-sources-retained",refusal=r.originalRef,before=before.originalRef,after=after.originalRef,
        ordinaryBaseline=baseline.originalRef,compatibleProject=normal,incompatibleProject=diagnostic}
end
