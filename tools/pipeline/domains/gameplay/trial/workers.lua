-- Join the entire worker log before selecting T..T+57. The worker's physical
-- line ordinal must survive selection, including unscored setup traffic.
function join(p,x,streams,t)
    local h,w=p.common,x.WorkerStreams[1]
    assert(#x.WorkerStreams==1 and h.matches(w,{process=x.Identity.Worker,Complete=true,Dropped=0,Exit=0})
        and h.integer(w.pid) and h.integer(w.incarnation),"missing complete owned worker")
    local links,cues={},{}
    for _,r in ipairs(x.AuthorityCapture) do
        if r.kind=="worker" or r.kind=="validatedWorkerReply" then
            assert(h.integer(r.incarnation) and h.integer(r.requestId) and h.integer(r.tick),
                "invalid Host exchange identity")
            local key=h.decimal(r.incarnation).."/"..h.decimal(r.requestId)
            if r.kind=="worker" then
                assert(not links[key] and h.integer(r.requestTick),"duplicate or malformed worker exchange")
                if r.outcome=="reply" then
                    assert(h.integer(r.workerPid) and r.returnedRequestId==r.requestId and
                        r.returnedIncarnation==r.incarnation,"wrong worker return identity")
                else
                    assert((r.outcome=="expired" or r.outcome=="unavailable" or r.outcome=="busy" or r.outcome=="fault")
                        and (not r.workerPid or r.workerPid==p.json.purenull or h.integer(r.workerPid))
                        and (r.returnedRequestId==nil or r.returnedRequestId==p.json.purenull)
                        and (r.returnedIncarnation==nil or r.returnedIncarnation==p.json.purenull),
                        "unknown or contradictory nonreply")
                end
                links[key]={exchange=r}
            else
                local link=links[key]
                assert(link and not link.validation and link.exchange.outcome=="reply" and
                    link.exchange.tick==r.tick and link.exchange.requestTick==r.tick and
                    h.integer(r.direction,-1) and r.direction<=1 and type(r.contactAck)=="boolean" and r.contact~=nil,
                    "validation lacks a preceding same-tick worker reply")
                if r.contact~=p.json.purenull then
                    local c=r.contact
                    assert(r.contactAck and p.data.is_object(c) and h.count(c)==3 and h.integer(c.cueId) and
                        not cues[c.cueId] and h.integer(c.bodyId) and h.integer(c.beginTick) and c.beginTick<r.tick,
                        "invalid or duplicate contact cue lineage")
                    cues[c.cueId]=true
                end
                link.validation=r
            end
        end
    end
    local replies=p.data.array()
    for i,r in ipairs(w.rows) do
        assert(h.matches(r,{kind="worker_completion",schemaVersion=1,pid=w.pid,incarnation=w.incarnation,
            sequence=i,outcome="reply"}) and h.integer(r.requestTick) and type(r.requestId)=="string"
            and r.requestId:match("^[1-9]%d*$"),"invalid worker completion")
        local link=links[h.decimal(r.incarnation).."/"..r.requestId]
        assert(link and not link.completion and link.exchange.workerPid==w.pid and
            link.exchange.requestTick==r.requestTick,"worker completion lacks its unique Host request")
        assert(h.integer(r.direction,-2147483648) and r.direction<=2147483647,"invalid worker direction")
        for _,field in ipairs({"steps","hits","contactAck"}) do
            assert(h.integer(r[field],0) and r[field]<=4294967295,"invalid worker reply word "..field)
        end
        local v=link.validation
        assert(not v or (v.direction==r.direction and (v.contactAck and 1 or 0)==r.contactAck),
            "independent worker words disagree with validation")
        link.completion=r
        if r.requestTick>=t and r.requestTick<=t+57 then table.insert(replies,r) end
    end
    for _,link in pairs(links) do
        assert(link.exchange.outcome~="reply" or link.completion,"Host reply lacks independent worker completion")
    end
    assert(#replies==#streams.HostExchanges,"wrong number of scored worker completions")
    local last,seen=t-1,{}
    for i,r in ipairs(replies) do
        local host=streams.HostExchanges[i]
        assert(host.tick>last and not seen[host.requestId] and host.outcome=="reply" and host.tick==r.requestTick and
            host.incarnation==r.incarnation and h.decimal(host.requestId)==r.requestId,"Host/worker exchange order differs")
        last,seen[host.requestId]=host.tick,true
    end
    local ack=streams.CueAcknowledgements[1]
    assert(streams.Authority[ack.tick-t].sequence<ack.sequence and
        (x.Leg~="impaired" or ack.direction==0),"cue lacks earlier physical begin or neutral acknowledgement")
    streams.WorkerReplies=replies
end
