-- Bind the unique public cue to a physical begin and a separately decoded
-- worker completion. A missing B delivery is meaningful only with both closed
-- recipient streams and the complete journal checked by the caller.
local function one(rows,select,label)
    local hit
    for _,row in ipairs(rows) do
        if select(row) then
            assert(not hit,"duplicate Full viewer "..label)
            hit=row
        end
    end
    assert(hit,"missing Full viewer "..label)
    return hit
end

local function edge(v,offset,before,after,hits,began,ended,overlap)
    local tick=v.anchor+offset
    local r=v.state.journal.commits[tick]
    assert(r and r.tick==tick and r.snapshotStatus=="observed" and r.snapshot.bodyId==v.body and
        r.snapshot.owner==v.roles.B.Player and r.snapshot.contacts==hits and
        r.beforeXMm==before and r.afterXMm==after and
        r.began==began and r.ended==ended and r.overlapping==overlap,"wrong Full viewer physical step +"..offset)
    return r
end

function verify(v,workers)
    local j,t=v.state.journal,v.anchor
    local a,b=v.roles.A,v.roles.B
    edge(v,1280,-90,-80,2,false,false,false)
    edge(v,1360,-80,-70,2,false,false,false)
    local begin=edge(v,1361,-70,-60,3,true,false,true)
    local leave=edge(v,1454,80,90,3,false,true,false)
    local function window(tick) return tick>=t+1214 and tick<=t+1469 end
    for _,lane in pairs(j.commits) do
        if window(lane.tick) then
            assert(lane.began==(lane.tick==begin.tick) and lane.ended==(lane.tick==leave.tick),
                "extra or missing viewer physical edge")
        end
    end
    local cue=one(j.cues,function(row) return window(row.tick) end,"committed cue")
    assert(v.src.positive(cue.id) and cue.tick>begin.tick and cue.tick<=t+1376,
        "viewer cue outside original contact window")
    local ack=one(j.rows,function(r)
        return r.kind=="validatedWorkerReply" and r.tick==cue.tick and v.data.is_object(r.contact)
            and r.contact.cueId==cue.id
    end,"validated contact acknowledgement")
    assert(ack.contactAck==true and ack.contact.bodyId==v.body and ack.contact.beginTick==begin.tick and
        begin.sequence<ack.sequence and ack.sequence<cue.sequence and v.src.positive(ack.requestId)
        and v.src.positive(ack.incarnation),"viewer cue lacks its physical begin")
    local exchange=one(j.rows,function(r)
        return r.kind=="worker" and r.requestId==ack.requestId and r.incarnation==ack.incarnation and r.tick==cue.tick
    end,"Host exchange")
    local link=one(workers,function(r)
        return v.data.is_object(r.validatedWorkerReply.contact) and r.exchange.tick>begin.tick and r.exchange.tick<=t+1376
    end,"independent worker acknowledgement")
    local worker=link.workerProcess
    assert(v.src.positive(worker) and worker~=a.Process and worker~=b.Process and worker~=v.host and
        link.hostProcess==v.host and link.disposition=="validated" and link.exchange.sequence==exchange.sequence and
        link.exchange.tick==cue.tick and link.exchange.requestId==ack.requestId and
        link.exchange.incarnation==ack.incarnation and exchange.sequence<ack.sequence and exchange.outcome=="reply"
        and link.completion.outcome=="reply" and link.validatedWorkerReply.sourceSequence==ack.sequence
        and link.workerReplyValues.contactAck==1,"viewer cue lacks validated independent worker words")
    local pub=one(j.rows,function(r)
        return r.kind=="publishCue" and (r.id==cue.id or window(r.tick))
    end,"cue publication")
    local function delivered(r) return r.id==cue.id or window(r.deliveredThrough) end
    local seen=one(v.recipients.A.Observations.cues,delivered,"A cue delivery")
    assert(pub.peer==a.Peer and pub.epoch==a.Epoch and pub.tick==cue.tick and pub.id==cue.id and
        pub.sequence>cue.sequence and seen.tick==cue.tick and seen.id==cue.id and
        seen.deliveredThrough>=cue.tick and seen.deliveredThrough<=t+1376,"wrong viewer publication or A delivery")
    for _,r in ipairs(v.recipients.B.Observations.cues) do
        assert(not delivered(r),"original B received or replayed a hidden contact cue")
    end
    return {Begin=begin.sequence,Exit=leave.sequence,Ack=ack.sequence,Cue=cue.sequence,APublication=pub.sequence}
end
