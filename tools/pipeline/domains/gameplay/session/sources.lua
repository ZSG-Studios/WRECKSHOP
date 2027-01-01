local identity=import("identity",{rootdir=os.scriptdir(),anonymous=true})
local json = import("core.base.json",{anonymous=true})
local bytes = import("core.base.bytes",{anonymous=true})

function positive(n)
    return identity.wide(n) or (type(n) == "number" and n > 0 and n%1 == 0 and n <= 9007199254740991)
end

function digest(s) return hash.sha256(bytes.new(s)):upper() end

function pin(value)
    return type(value) == "string" and #value == 64 and value:match("^[A-F0-9]+$") ~= nil
end

local function utf8_text(raw)
    local i=1
    while true do
        i=raw:find("[\128-\255]",i)
        if not i then return end
        local b,c=raw:byte(i,i+1)
        local n=b<224 and 1 or b<240 and 2 or 3
        assert(b>=194 and b<=244 and i+n<=#raw and (b~=224 or c>=160) and (b~=237 or c<=159)
            and (b~=240 or c>=144) and (b~=244 or c<=143),"Invalid UTF-8 scalar in captured evidence")
        for j=i+1,i+n do
            local v=raw:byte(j)
            assert(v>=128 and v<=191,"Invalid UTF-8 continuation in captured evidence")
        end
        i=i+n+1
    end
end

function read(file,expected,header,limit)
    assert(type(file) == "string" and not file:find("%z") and not file:find("$(",1,true), "invalid evidence path")
    file = path.absolute(file)
    local current = file
    while true do
        local parent = path.directory(current)
        local checked = current:match("^%a:$") and current .. "/" or current
        if parent == current and checked == current then break end
        assert(not os.islink(checked),"linked gameplay evidence")
        if checked ~= current or not parent or parent == "" then break end
        current = parent
    end
    assert(os.isfile(file),"missing gameplay evidence")
    local size=os.filesize(file)
    assert(size and size>0 and (not limit or size<=limit),"empty or oversized gameplay evidence")
    local raw = io.readfile(file,{encoding="binary"})
    local sha = digest(raw)
    assert(#raw == size and hash.sha256(file):upper() == sha,"empty, changed or malformed gameplay evidence")
    if expected then assert(pin(expected) and sha == expected,"gameplay evidence differs from independent pin") end
    if header then
        local first=raw:find("\n",1,true)
        assert(first and first>1 and first<=65538,"incomplete crash identity header")
        raw=raw:sub(1,first)
    end
    assert(not raw:find("%z"),"invalid evidence contents")
    utf8_text(raw)
    return raw,sha
end

function basename(directory,name)
    assert(type(name) == "string" and name:match("^[%w_%-][%w_.%-]*$") and path.filename(name) == name,"invalid public basename")
    return path.join(directory,name)
end

function lines(raw)
    local result = {}
    for line in (raw .. (raw:sub(-1) == "\n" and "" or "\n")):gmatch("([^\n]*)\n") do
        table.insert(result,(line:gsub("\r$","")))
    end
    assert(#result>0,"empty public log")
    return result
end

function rows(raw,data)
    local result = {}
    for i,line in ipairs(lines(raw)) do
        local row = data.decode(line,"public record " .. i)
        assert(data.is_object(row),"expected one public record")
        table.insert(result,row)
    end
    return result
end

-- Only an incomplete original PF1 frame or client link is covered. Match the
-- writer's field order and value shapes without completing or decoding the tail.
local function torn_client_row(tail, sequence)
    local pos, incomplete = 1, false
    local function choose(...)
        if incomplete then return end
        local rest = tail:sub(pos)
        for _, literal in ipairs({...}) do
            if rest:sub(1,#literal)==literal then
                pos=pos+#literal
                return literal
            end
            if literal:sub(1,#rest)==rest then
                incomplete=true
                return
            end
        end
        raise("invalid original B capture tail")
    end
    local function uint(limit, positive_only)
        if incomplete then return end
        if pos>#tail then incomplete=true; return end
        local value=tail:sub(pos):match("^%d+")
        limit=limit or "18446744073709551615"
        assert(value and not value:match("^0%d") and (not positive_only or value~="0") and
            (#value<#limit or (#value==#limit and value<=limit)),"invalid original B capture tail")
        pos=pos+#value
    end
    local function optional(name)
        choose(',"'..name..'":')
        if tail:sub(pos,pos)=="n" then choose("null") else uint() end
    end
    local function metric(name,extent)
        choose(',"'..name..'":{')
        if choose('"value":','"unavailable":')=='"value":' then
            if extent then
                choose("["); uint("4294967295"); choose(","); uint("4294967295"); choose("]")
            elseif name=="qualityProfile" or name=="displayMillihz" then
                uint("4294967295")
            else
                uint("18446744073709551615999999999")
            end
        else
            choose('"notSampled"','"unsupported"','"notApplicable"','"pending"','"disabled"')
        end
        choose("}")
    end
    local suffix=',"sequence":'..tostring(sequence)..',"elapsedNs":'
    local frame='{"kind":"frame"'..suffix
    local link='{"kind":"link"'..suffix
    local kind=choose(frame,link)
    uint("18446744073709551615999999999")
    local field=kind==link and ',"phase":' or ',"frame":'
    local has_qpc=choose(field,',"h11Qpc":')==',"h11Qpc":'
    if has_qpc then
        uint("9223372036854775807",true)
        choose(field)
    end
    if kind==link then
        local phase
        if has_qpc then
            phase=choose('"clientConfirmed"')
        else
            phase=choose('"input"','"clientConfirmed"')
        end
        choose(',"epoch":'); uint()
        choose(',"inputSequence":')
        if phase=='"input"' then uint() else choose("null") end
        choose(',"requestId":null,"tick":'); uint()
        optional("frame")
        choose("}")
        assert(incomplete,"invalid original B capture tail")
        return
    end
    uint()
    optional("epoch"); optional("confirmedTick")
    for _, name in ipairs({"appIntervalNs","cpuTimeNs","inputSampleNs","renderExtent","outputExtent",
        "qualityProfile","presentIntervalNs","gpuTimeNs","displayMillihz","inputToVisibleNs"}) do
        metric(name,name=="renderExtent" or name=="outputExtent")
    end
    choose("}")
    assert(incomplete,"invalid original B capture tail")
end

-- Decode only an LF-complete view, after the callers preserve the original.
function rejoin_capture(raw,data,role,original,crash)
    assert(#raw<=67108864,"oversized original rejoin capture")
    local prefix,tail=raw,nil
    if raw:sub(-1)~="\n" then
        local stop=original.stopDiagnostics
        local proof=stop and stop.crash
        local code=0x57534352
        assert(crash and role=="B" and original.role=="B" and original.attempt==1 and original.stop=="Crash"
            and original.closed==true and original.cleanup_failed==false and original.substep=="complete"
            and original.exit==code and original.code==code and stop and stop.verdict=="crash-exit"
            and stop.code==code and stop.epoch==original.baselineEpoch and positive(stop.epoch)
            and type(original.capture)=="string" and #original.capture==32 and original.capture:match("^%x+$")
            and stop.capture==original.capture and pin(stop.terminalSha256)
            and type(original.terminal_sha256)=="string" and original.terminal_sha256:upper()==stop.terminalSha256
            and type(original.crash_request)=="string" and #original.crash_request==32 and original.crash_request:match("^%x+$")
            and proof and proof.schema==1 and proof.event=="crash" and proof.role=="B" and proof.attempt==1
            and positive(original.pid) and proof.pid==original.pid and proof.capture==original.capture
            and proof.code==code and proof.request==original.crash_request,
            "unterminated rejoin capture outside original B crash")
        local last=assert(raw:match("^.*()\n"),"missing complete original B capture row")
        prefix,tail=raw:sub(1,last),raw:sub(last+1)
        assert(#tail<=65536,"invalid original B capture tail")
    end
    local decoded=rows(prefix,data)
    if tail then
        assert(decoded[#decoded].kind~="end","bytes after complete original B capture")
        assert(#decoded>1 and decoded[1].kind=="capture" and decoded[#decoded].sequence==#decoded-1,
            "missing complete original B capture row")
        torn_client_row(tail,#decoded)
    end
    return decoded,prefix
end

function header(h,session,process,role)
    assert(h.kind == "capture" and h.schemaVersion == 1 and h.role == role and h.process == process and
           h.runId == session and h.sessionId == session,"public capture identity differs for " .. role)
end

function journal(raw,data,session,process,display,run)
    assert(raw:sub(-1) == "\n", "unterminated authority input")
    local all = rows(raw,data)
    local h,t = all[1],all[#all]
    assert(h.kind == "authorityCapture" and h.schemaVersion == 1 and h.process == process and
           h.runId == (run or session) and h.sessionId == session and #all >= 3, "authority trace identity mismatch")
    assert(t.kind == "end" and t.complete == true and t.stopComplete == true and t.attempted == #all-2 and
           t.written == t.attempted and t.incompleteTicks == 0 and t.workerTelemetryDrops == 0 and t.droppedRecords == 0,
           "missing complete authority footer")
    local j = {header=h,footer=t,rows={},commits={},published={},effects={},collected={},cues={},admissions={},retired={}}
    local ordinals, applied, declarations = {}, {}, {}
    for i=2,#all-1 do
        local r = all[i]
        assert(r.sequence == i-1 and type(r.kind) == "string","authority sequence gap")
        assert(r.kind~="end" and r.kind~="authorityCapture" and (r.kind~="hostStop" or i==#all-1),
            "interior journal header, footer or stop")
        table.insert(j.rows,r)
        if r.kind == "laneCommit" then
            assert(positive(r.tick) and not j.commits[r.tick] and r.snapshotStatus=="observed","missing or duplicate commit")
            j.commits[r.tick]=r
        elseif r.kind == "publishState" then
            assert(positive(r.peer) and positive(r.epoch) and positive(r.tick))
            local key = identity.publication(r.peer,r.epoch,r.tick)
            assert(not j.published[key],"duplicate publication")
            j.published[key] = r
        elseif r.kind == "admittedPeer" then
            assert(positive(r.peer) and positive(r.epoch) and positive(r.player) and not j.admissions[r.epoch],"ambiguous peer")
            if display and (r.tick==nil or r.tick==json.purenull) then
                assert(not declarations[r.epoch],"repeated admission declaration")
                declarations[r.epoch]=r
            else
                local pending=declarations[r.epoch]
                assert(not pending or (positive(r.tick) and pending.player==r.player and pending.peer==r.peer),
                    "different activation from declared admission")
                declarations[r.epoch]=nil
                j.admissions[r.epoch]=r
            end
        elseif r.kind == "retiredPeer" then
            local admitted=positive(r.epoch) and j.admissions[r.epoch]
            assert(admitted and admitted.peer==r.peer and admitted.player==r.player and not j.retired[r.epoch],
                "unmatched retirement")
            j.retired[r.epoch]=r
        elseif r.kind == "committedCue" then
            assert(positive(r.id) and positive(r.tick)); table.insert(j.cues,r)
        elseif r.kind == "host_input_collected" then
            if r.collectOrdinal and r.collectOrdinal ~= json.purenull then
                assert(positive(r.collectOrdinal) and not ordinals[r.collectOrdinal],"duplicate collect ordinal")
                ordinals[r.collectOrdinal]=true
            end
            j.collected[r.sequence]=r
        elseif r.kind == "appliedLaneInput" then
            assert(positive(r.collectOrdinal) and not applied[r.collectOrdinal],"duplicate applied ordinal")
            applied[r.collectOrdinal]=true
            table.insert(j.effects,r)
        end
    end
    for _ in pairs(declarations) do raise("unmatched admission declaration") end
    local last = j.rows[#j.rows]
    assert(last.kind=="hostStop" and positive(last.tick) and last.tick==t.lastTick and last.appExitCode==0,"missing original Host stop")
    return j
end

function client(log,data)
    local function identifier(s)
        assert(s and s:match("^[1-9]%d*$"),"invalid client identifier")
        local value=data.decode(s,"client identifier")
        assert(positive(value),"inexact client identifier")
        return value
    end
    local c = {snapshots={},cues={},inputs={},byTarget={},cursor=1}
    local last,sequence = nil,0
    for i,line in ipairs(log) do
        if line:find("client_observation ",1,true)==1 then
            local epoch,tick,body,x,y,z,owner,revision,hits,base = line:match(
                "^client_observation local_us=%d+ epoch=(%d+) tick=(%d+) body_id=(%d+) position_mm=%[(%-?%d+), (%-?%d+), (%-?%d+)%] owner=(%S+) revision=(%d+) contacts=(%d+) baseline=(%a+)$")
            assert(epoch and (base=="true" or base=="false") and (owner=="None" or owner:match("^Some%(%d+%)$")),"malformed client observation")
            local r={line=i,epoch=tonumber(epoch),tick=tonumber(tick),bodyId=identifier(body),contacts=tonumber(hits),
                     revision=tonumber(revision),baseline=base=="true",positionMm={tonumber(x),tonumber(y),tonumber(z)},
                     owner=owner=="None" and json.purenull or identifier(owner:match("%d+"))}
            assert(positive(r.epoch) and positive(r.tick) and positive(r.bodyId))
            if not last then assert(r.baseline,"missing first baseline"); c.baseline = r
            else assert(not r.baseline and r.tick > last.tick and r.epoch==last.epoch,"duplicate baseline or unordered client tick") end
            c.snapshots[r.tick],last = r,r
        elseif line:find("client_view ",1,true)==1 then
            local ep,t,b=line:match("^client_view phase=movement local_us=%d+ epoch=(%d+) tick=(%d+) body_id=(%d+)$")
            assert(ep and not c.view,"missing or duplicate client view")
            c.view={epoch=tonumber(ep),tick=tonumber(t),bodyId=identifier(b)}
        elseif line:find("client_cue ",1,true)==1 then
            local ep,t,id=line:match("^client_cue local_us=%d+ epoch=(%d+) tick=(%d+) id=(%d+)$")
            assert(ep and last and tonumber(ep)==last.epoch and tonumber(t)<=last.tick,"unconfirmed cue")
            table.insert(c.cues,{line=i,tick=tonumber(t),id=identifier(id),deliveredThrough=last.tick})
        elseif line:find("client_input ",1,true)==1 then
            local ep,seq,t,target,act=line:match("^client_input local_us=%d+ epoch=(%d+) sequence=(%d+) confirmed_tick=(%d+) target_tick=(%d+) action=(%a+)$")
            assert(ep and last and tonumber(ep)==last.epoch and tonumber(t)==last.tick and tonumber(seq)>sequence,
                   "input does not cite latest preceding confirmation")
            sequence = tonumber(seq)
            local r={epoch=tonumber(ep),sequence=sequence,confirmedTick=tonumber(t),targetTick=tonumber(target),action=act,line=i}
            assert(not c.byTarget[r.targetTick] and r.confirmedTick>=r.targetTick-6 and r.confirmedTick<r.targetTick,
                   "duplicate or outside six-tick offer window")
            table.insert(c.inputs,r)
            c.byTarget[r.targetTick]=r
        end
    end
    assert(c.baseline and c.view and c.view.epoch==c.baseline.epoch and c.snapshots[c.view.tick] and
           c.snapshots[c.view.tick].bodyId==c.view.bodyId,"missing client view or matching confirmed snapshot")
    return c
end

-- Read only already released public originals. Custody, slot and common
-- Windows scope review stay with the caller. No launch or guest verdict.
local contact_dir=path.join(os.scriptdir(),"../contact")
function contact_originals(data,selection,anchor,opening,closed)
    local live=import("live",{rootdir=contact_dir,anonymous=true})
    local function original(ref)
        assert(data.is_object(ref) and pin(ref.Sha256),"missing independent ContactDenial pin")
        return (read(ref.Path,ref.Sha256,false,67108864))
    end
    local function copy(record)
        local out={}
        for k,v in pairs(record) do out[k]=v end
        return out
    end
    local first=copy(opening)
    first.Authority,first.Capture,first.Script=original(opening.Authority),original(opening.Capture),original(opening.Script)
    if closed==nil then return live.prefix(data,selection,anchor,first) end
    local last=copy(closed)
    last.Authority,last.Script=original(closed.Authority),original(closed.Script)
    for _,role in ipairs({"A","B"}) do
        local entry=copy(closed[role])
        entry.Log,entry.Capture=original(entry.Log),original(entry.Capture)
        if entry.Presenter~=nil then entry.Presenter=original(entry.Presenter) end
        last[role]=entry
    end
    return live.review(data,selection,anchor,first,last)
end

function effect(j,e,admission,client)
    for _,k in ipairs({"peer","epoch","player","inputSequence","targetTick","tick","collectOrdinal","collectedRef","commitRef","bodyId"}) do
        assert(positive(e[k]),"missing typed applied " .. k)
    end
    local commit,collect,offer = j.commits[e.tick],j.collected[e.collectedRef],client.byTarget[e.targetTick]
    assert(commit and collect and offer and commit.sequence==e.commitRef and collect.sequence<commit.sequence and
        commit.sequence<e.sequence and e.tick==e.targetTick and commit.snapshot.bodyId==e.bodyId and
        offer.sequence==e.inputSequence and offer.action==e.action and positive(collect.collectedTick) and
        collect.collectedTick<=e.tick,"applied action missing original input, collection or commit")
    for _,k in ipairs({"peer","epoch","player"}) do assert(admission[k]==e[k] and e[k]==collect[k]) end
    for _,k in ipairs({"targetTick","inputSequence","action","collectOrdinal"}) do assert(e[k]==collect[k]) end
    if e.action=="take" then
        assert((e.requestId==nil or e.requestId==json.purenull) and
               (e.beforeOwner==json.purenull or positive(e.beforeOwner)) and e.beforeOwner~=e.afterOwner and
               e.afterOwner==admission.player and (e.beforeRevision==0 or positive(e.beforeRevision)) and
               positive(e.afterRevision) and e.afterRevision>e.beforeRevision and
               e.afterRevision==commit.snapshot.revision and e.afterOwner==commit.snapshot.owner,"owner transition differs")
    else
        assert((e.action=="left" or e.action=="right") and positive(e.requestId) and e.requestId==commit.requestId and
               type(e.beforeXMm)=="number" and type(e.afterXMm)=="number" and e.beforeXMm%1==0 and e.afterXMm%1==0 and
               e.beforeXMm==commit.beforeXMm and e.afterXMm==commit.afterXMm and
               commit.committedDirection==(e.action=="right" and 1 or -1),"motion and authority differ")
    end
    return {InputLine=offer.line,Collection=collect.sequence,CollectOrdinal=collect.collectOrdinal,Effect=e.sequence,Commit=commit.sequence}
end
