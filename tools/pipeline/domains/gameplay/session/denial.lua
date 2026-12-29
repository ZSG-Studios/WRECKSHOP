local identity=import("identity",{rootdir=os.scriptdir(),anonymous=true})
-- Independent AddonDenial intake for a closed ordinary Full collection.
-- Evidence about per-player display settings belongs to a different run.
local function nonblank(v)
    return type(v) == "string" and v:find("%S") ~= nil
end

local function equal(data,a,b)
    if a == b then return true end
    if type(a) ~= "table" or type(b) ~= "table" or data.is_array(a) ~= data.is_array(b)
        or data.is_object(a) ~= data.is_object(b) then return false end
    for k,v in pairs(a) do if not equal(data,v,b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end

local function intake(ctx,flags,state,src,dir)
    local data, files = state.data, state.files
    assert(nonblank(flags["review-input"]) and nonblank(flags["review-input-sha256"])
        and not flags["full-display-review-input"] and not flags["full-display-review-input-sha256"]
        and not flags["interruption-receipt"] and not flags["peer-expiry-receipt"],
        "Expected separate AddonDenial intake only")
    local file = path.absolute(flags["review-input"],ctx.root)
    local raw, digest = src.read(file,flags["review-input-sha256"]:upper())
    assert(not files[file], "Reused review source")
    files[file] = digest
    local review = data.decode(raw,"independent AddonDenial review")
    local l, result, plan = state.launcher, state.receipt, state.plan
    local original, startup = review.OriginalPlan, l.d29StartupBinding
    assert(review.Subject == "addon-read-denial" and review.RunId == l.runId and nonblank(review.FullDisplayRunId)
        and review.FullDisplayRunId:lower() ~= l.runId:lower() and review.PlanSha256 == state.pins.Plan
        and src.pin(review.LauncherSha256) and review.LauncherSha256 == state.pins.Launcher
        and src.pin(review.ResultSha256) and review.ResultSha256 == state.pins.Receipt
        and data.is_object(review.LogSha256) and data.is_object(original) and original.FullDisplay == nil
        and original.D29Exercise == nil and original.AnchorTick == l.anchorTick and l.mode == "Full" and result.mode == "Full"
        and plan.D29Exercise == "AddonDenial" and plan.FullDisplay == nil and l.fullDisplayApplication == nil
        and nonblank(review.ReviewRef) and data.is_object(startup) and review.ReviewRef == startup.ReviewRef
        and startup.Case == "AddonDenial" and startup.NativeCaseExpected == "AddonDenial" and startup.ClaimsOnly == true
        and startup.Run == l.sessionId and startup.Session == l.sessionId and startup.HostProcess == data.decode("null")
        and src.positive(review.HostProcess) and review.HostProcess == state.records.Host.identity,
        "Missing independent original AddonDenial intake")
    local projected = {D29Exercise="AddonDenial"}
    for key,value in pairs(original) do projected[key] = value end
    assert(equal(data,projected,plan), "Original AddonDenial plan differs beyond its annotation")
    local authored = import("plan.full",{rootdir=dir,anonymous=true}).verify_closed(ctx,state,original,src)
    local ticks = {}
    for _,sample in ipairs(authored.Samples) do
        if sample.Tick then ticks[sample.Id] = l.anchorTick+sample.Tick end
    end
    local host = state.records.Host
    local s = {src=src, data=data, review=review, launcher=l, plan=plan, host=host, journal=state.journal,
        anchor=l.anchorTick, beginTick=l.anchorTick+1361, deadline=l.anchorTick+1376, visibleTick=l.anchorTick+1469,
        ticks=ticks, controls={}, journalName=host.trace..".authority.jsonl"}
    local null = data.decode("null")
    s.absent = function(v) return v == nil or v == null end
    local journal_file = src.basename(state.logs,s.journalName)
    s.journalSha = files[journal_file]
    assert(src.pin(s.journalSha) and review.LogSha256[s.journalName] == s.journalSha,
        "Original denial journal differs from the independent digest")
    s.read = function(name)
        assert(not ctx.cancelled() and nonblank(name) and #name <= 128 and name:match("^[A-Za-z0-9][A-Za-z0-9.%-]*$")
            and name:sub(-1) ~= "." and src.pin(review.LogSha256[name]), "Missing independently pinned denial source")
        local source = src.basename(state.logs,name)
        assert(not files[source], "Reused AddonDenial source " .. name)
        local bytes, sha = src.read(source,review.LogSha256[name],false,67108864)
        files[source] = sha
        assert(bytes:sub(-1) == "\n", "Incomplete denial log line")
        local text = bytes:gsub("^\239\187\191","")
        for line in text:gmatch("([^\n]*)\n") do
            local body = line:gsub("\r$","")
            assert(#body <= 65536 and not body:find("\r",1,true), "Oversized or malformed denial source line")
        end
        return text
    end
    return s
end

local function authority(s)
    local last = 0
    for _,row in ipairs(s.journal.rows) do
        assert(row.kind ~= "viewerDisplaySettings" and row.kind ~= "viewerDisplayScheduled" and row.kind ~= "viewerDisplay",
               "AddonDenial cannot reuse per-player visibility evidence")
        if row.kind == "laneCommit" then
            assert(row.tick == last+1 and row.snapshotStatus == "observed" and s.data.is_object(row.snapshot),
                   "Missing consecutive denial commit")
            last = row.tick
        elseif row.kind == "committedCue" or row.kind == "publishCue" then
            assert(s.src.positive(row.tick) and (row.tick < s.beginTick or row.tick > s.visibleTick),
                "Host emitted a denied or backfilled cue")
        end
    end
    local onset = s.journal.commits[s.beginTick]
    assert(onset and onset.began == true and s.src.positive(onset.snapshot.bodyId) and last >= s.visibleTick,
        "Missing physical onset or restoration")
    s.beginSequence = onset.sequence
    s.contacts = {{s.beginTick-1,2},{s.beginTick,3},{s.deadline,3},{s.visibleTick,3}}
    for _,entry in ipairs(s.contacts) do
        local snap = s.journal.commits[entry[1]].snapshot
        assert(snap.bodyId == onset.snapshot.bodyId and snap.contacts == entry[2],
            "Third contact or retained count differs at " .. entry[1])
    end
end

local function recipient(s,record)
    local capture = s.src.rows(s.read(record.trace),s.data)
    local footer = capture[#capture]
    s.src.header(capture[1],s.launcher.sessionId,record.identity,"client")
    assert(#capture >= 3 and footer.kind == "end" and footer.attempted == #capture-2 and footer.written == footer.attempted
        and footer.droppedRecords == 0, "Incomplete original AddonDenial client capture")
    for i=2,#capture-1 do
        assert(capture[i].sequence == i-1 and capture[i].kind ~= "end" and capture[i].kind ~= "capture",
            "Unordered denial capture")
    end
    local client = s.src.client(s.src.lines(s.read(record.log)),s.data)
    local binding = s.journal.admissions[client.baseline.epoch]
    assert(binding and s.src.positive(binding.player) and s.src.positive(binding.tick) and binding.tick <= client.baseline.tick
        and (s.absent(record.peer) or record.peer == binding.peer), "Unbound original denial recipient")
    local publication = s.journal.published[identity.publication(binding.peer,binding.epoch,s.visibleTick)]
    local snapshot = s.journal.commits[s.visibleTick].snapshot
    local sample = client.snapshots[s.visibleTick]
    assert(publication and sample, "Missing restored denial recipient observation")
    for _,row in ipairs({sample,publication.state}) do
        assert(row.bodyId == snapshot.bodyId and row.revision == snapshot.revision and row.contacts == snapshot.contacts
            and row.owner == snapshot.owner and #row.positionMm == 3 and #snapshot.positionMm == 3
            and equal(s.data,row.positionMm,snapshot.positionMm), "Restored public recipient state differs from Host")
    end
    assert(s.data.is_object(publication.state), "Missing restored state publication")
    for _,cue in ipairs(client.cues) do
        assert(cue.tick < s.beginTick or cue.tick > s.visibleTick, "Recipient observed a denied or backfilled cue")
    end
    return binding
end

function run(ctx, flags, state, src, dir)
    local s = intake(ctx,flags,state,src,dir)
    local options = {rootdir=dir,anonymous=true}
    local workers = import("session.denial_workers",options)
    local receipts = import("session.denial_receipts",options)
    authority(s)
    workers.index(s)
    local controls = receipts.join(s)
    local denied = workers.verify(s)
    local a, b = recipient(s,state.records.A), recipient(s,state.records.B)
    assert(a.epoch ~= b.epoch and a.player ~= b.player and state.records.A.identity ~= state.records.B.identity,
           "Original recipients overlap")
    for _,sample in ipairs(s.contacts) do
        assert(s.journal.commits[sample[1]].snapshot.owner == b.player,
               "Third contact checkpoint belongs to the wrong player")
    end
    -- normalize.run rechecks every consumed file before publishing this result.
    return {Result="pass",D29Exercise="AddonDenial",JournalSha256=s.journalSha,Scope="addon-read-denial",
        Status="observed-denial-and-restoration",RunId=s.launcher.runId,BeginTick=s.beginTick,ReplyDeadline=s.deadline,
        RestoredVisibilityTick=s.visibleTick,ControlReceipts=controls,DeniedReplies=denied,
        OtherAdverseVerdicts="require-independent-review"}
end
