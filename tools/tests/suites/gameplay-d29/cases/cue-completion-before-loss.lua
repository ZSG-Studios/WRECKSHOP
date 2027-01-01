-- The interrupted worker's cue completion counts only when the whole cue was
-- journalled before the qualified loss.
function check(ctx)
    local workers = import("tools.pipeline.domains.gameplay.session.workers", {rootdir=ctx.root, anonymous=true})
    local function accepted(change)
        local h = {cues={{sequence=40, id=1}}, cuePublications={{sequence=41, id=1}}}
        local lost = {loss={sequence=50}, q={exitCode=1, sequence=51}, old={exit=1}}
        local exchange = {sequence=38}
        local validated = {sourceSequence=39, contact={bodyId=1, beginTick=5361, cueId=1}}
        if change then change(h, lost, exchange, validated) end
        return workers.cue_before_loss(h, lost, exchange, validated)
    end

    assert(accepted(), "The planned interrupted cue worker was refused")
    for name, change in pairs({
        ["loss before the exchange"] = function(h, lost) lost.loss.sequence = 38 end,
        ["loss before the acknowledgment"] = function(h, lost) lost.loss.sequence = 39 end,
        ["loss before the committed cue"] = function(h, lost) lost.loss.sequence = 40 end,
        ["loss before the publication"] = function(h, lost) lost.loss.sequence = 41 end,
        ["qualification before the publication"] = function(h, lost) lost.q.sequence = 41 end,
        ["unpublished cue"] = function(h) h.cuePublications = {} end,
        ["uncommitted cue"] = function(h) h.cues = {} end,
        ["no contact"] = function(h, lost, exchange, validated) validated.contact = nil end,
        ["different exit code"] = function(h, lost) lost.q.exitCode = 2 end,
        ["no qualification exit code"] = function(h, lost) lost.q.exitCode = nil end,
    }) do
        assert(not accepted(change), "Accepted a completion with " .. name)
    end

    -- The same rule through the join of one reply from the interrupted worker.
    local function joined(contact, loss)
        local validated = {sourceSequence=39, direction=1, contactAck=contact ~= nil, contact=contact}
        local exchange = {sequence=38, tick=5370, requestTick=5370, workerPid=300, outcome="reply",
                          returnedRequestId=7, returnedIncarnation=2}
        local s = {records={Host={identity=10}}, plan={FullDisplay={}}, data={array=function() return {} end}}
        local h = {worker={["2/7"]=exchange}, validated={["2/7"]=validated}, joined={}, display={},
                   lane={[5370]={requestId=7, beforeXMm=0, afterXMm=10}},
                   cues={{sequence=40, id=1}}, cuePublications={{sequence=41, id=1}}}
        local out = {worker={}, interruptedWorker={committedPrefix={}, observedWithoutLaneMotion={}}}
        local lost = {loss={sequence=loss}, q={exitCode=1, sequence=51, tick=5400}, old={exit=1}}
        local row = {kind="worker_completion", schemaVersion=1, pid=300, incarnation=2, sequence=1,
                     requestId="7", requestTick=5370, outcome="reply", direction=1, steps=1, hits=0,
                     contactAck=contact and 1 or 0}
        workers.completion(s, h, out, lost, {pid=300, identity=30}, {incarnation=2, sequence=20}, nil,
            row, 1, true)
        assert(#out.interruptedWorker.committedPrefix == 1, "The interrupted prefix lost its commit")
        return h.display
    end
    local contact = {bodyId=1, beginTick=5361, cueId=1}
    local rows = joined(contact, 50)
    assert(#rows == 1 and rows[1].interruptedWorker == true and rows[1].disposition == "validated",
           "The interrupted worker's cue reply was not joined once")
    assert(#joined(nil, 50) == 0, "Joined a lost worker's reply without a contact")
    assert(#joined(contact, 41) == 0, "Joined a cue published at the loss")
    return true
end
