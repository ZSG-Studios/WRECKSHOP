-- Independently read the public native observations retained by live-session.
-- The authority journal and worker completion stream cannot establish a birth.
local identity=import("identity",{rootdir=os.scriptdir(),anonymous=true})

local function integer(v,min,max)
    return type(v)=="number" and v%1==0 and v>=min and v<=max
end

local function utc(ticks)
    assert(type(ticks)=="string" and ticks:match("^[1-9]%d*$") and #ticks>=18 and #ticks<=19,
        "Missing native process clock")
    -- Convert whole seconds only. A FILETIME does not fit in a Lua double.
    local seconds=tonumber(ticks:sub(1,-8))-11644473600
    assert(seconds>=0 and seconds<253402300800,"Native process time out of range")
    return os.date("!%Y-%m-%dT%H:%M:%S",seconds).."."..ticks:sub(-7).."Z"
end

local function retained(s,src,file,pin)
    assert(src.pin(pin) and not s.files[file],"Missing or repeated native lifetime source")
    local raw,sha=src.read(file,pin,false,131072)
    s.files[file]=sha
    return raw
end

local function host_exit(s,src,directory,host)
    local file=path.join(directory,"Host","exit.json")
    local marker=s.data.decode(retained(s,src,file,host.exitSha256),file)
    assert(s.data.is_object(marker) and marker.schema==1 and host.directory=="Host" and
        host.closed==true and host.cleanup_failed==false and host.substep=="complete" and
        type(host.capture)=="string" and host.capture~="" and marker.capture==host.capture and
        integer(host.pid,1,4294967295) and marker.pid==host.pid and marker.code==host.code and
        host.code==host.exit and marker.birthId==host.birthId and marker.exitTime==host.exitTime and
        marker.startedAt==host.startedAt and marker.exitedAt==host.exitedAt and
        host.startedAt==utc(host.birthId) and host.exitedAt==utc(host.exitTime) and host.startedAt<host.exitedAt,
        "Native Host exit receipt differs from the launcher")
end

local function pair(s,src,host,w,i,leaf)
    local r=w.lifetime
    local file=src.basename(s.logs,leaf)
    assert(r.sourceLeaf==leaf and r.sha256==s.logSha256[leaf],"Worker lifetime log pin differs")
    local raw=retained(s,src,file,r.sha256)
    local first,last=raw:match("^([^\r\n]+)\n([^\r\n]+)\n$")
    assert(first and last,"Expected exactly one native worker start and exit")
    local a,b=s.data.decode(first,leaf.."#1"),s.data.decode(last,leaf.."#2")
    assert(s.data.is_object(a) and s.data.is_object(b) and a.schema==1 and b.schema==1 and
        a.event=="started" and b.event=="exited" and a.startedRef==leaf.."#1" and b.exitedRef==leaf.."#2" and
        a.exitedRef==nil and a.exitSequence==nil and a.exited==nil and a.exitCode==nil and
        b.startedRef==nil and b.startSequence==nil and
        r.startedRef==a.startedRef and r.exitedRef==b.exitedRef and a.startSequence==2*i-1 and b.exitSequence==2*i and
        r.startSequence==a.startSequence and r.exitSequence==b.exitSequence,"Wrong native worker pair or source reference")
    for _,key in ipairs({"sourceId","pid","birthId","incarnation","parentPid","parentBirthId"}) do
        assert(a[key]==b[key] and a[key]==r[key],"Worker lifetime identity differs at "..key)
    end
    assert(a.sourceId=="windows-host-"..identity.decimal(host.pid).."-"..host.birthId and
        a.parentPid==host.pid and a.parentBirthId==host.birthId and w.parentBirthId==host.birthId and
        integer(a.pid,1,4294967295) and a.pid~=host.pid and w.pid==a.pid and w.hostPid==host.pid and
        a.birthId==w.birthId and a.birthId==identity.decimal(w.identity) and w.incarnation==a.incarnation and
        r.startedAt==utc(a.birthId) and r.exitedAt==utc(b.exited) and r.exitTime==b.exited and
        host.startedAt<=r.startedAt and r.startedAt<r.exitedAt and r.exitedAt<=host.exitedAt and
        w.startedAt==r.startedAt and w.exitedAt==r.exitedAt and integer(b.exitCode,-2147483648,2147483647) and
        b.exitCode==r.exitCode and w.exit==b.exitCode,"Worker lifetime does not belong to the recorded Host")
end

function verify(s,directory,src)
    local l,host=s.launcher,s.records.Host
    assert(l.host=="windows" and l.target=="windows" and l.logDirectory=="logs" and s.receipt.error==nil and
        s.data.is_object(l.roleIdentities) and src.pin(host.stderrSha256) and s.logSha256[host.stderr]==host.stderrSha256 and
        s.data.is_array(l.workers) and #l.workers>0 and l.roleIdentities.Host==host.identity,
        "Missing portable Host and worker collection")
    host_exit(s,src,directory,host)
    local leaves,interrupted,previous={},nil,nil
    for i,w in ipairs(l.workers) do
        assert(s.data.is_object(w) and w.role=="Worker" and w.log=="worker.log" and
            s.data.is_object(w.lifetime) and integer(w.incarnation,1,9007199254740991),"Missing native worker lifetime")
        local id=identity.decimal(w.incarnation)
        local leaf="worker.log.lifetime-"..id..".jsonl"
        local log=w.incarnation==1 and "worker.log" or "worker.log.incarnation-"..id
        assert(not leaves[leaf] and src.pin(s.logSha256[log]) and
            (not previous or (previous.incarnation<w.incarnation and previous.exitedAt<=w.startedAt)),
            "Repeated, out-of-order or unpinned worker stream")
        pair(s,src,host,w,i,leaf)
        if w.exit==0 then
            assert(w.stop=="Clean","Clean worker has a conflicting disposition")
        else
            local o=l.workerInterruption
            assert(not interrupted and l.mode=="Full" and w.stop=="deliberate-interruption" and s.data.is_object(o) and
                o.hostProcess==host.identity and o.process==w.identity and o.pid==w.pid and o.incarnation==w.incarnation,
                "Worker exit lacks its original launcher interruption receipt")
            interrupted=o
        end
        leaves[leaf],previous=true,w
    end
    if interrupted then
        assert(previous.exit==0 and previous.identity==interrupted.replacementProcess and
            previous.incarnation==interrupted.replacementIncarnation,"Missing original replacement worker exit")
    else
        assert(l.workerInterruption==nil or l.workerInterruption==s.data.decode("null"),"Unrelated interruption receipt")
    end
    for name in pairs(s.logSha256) do
        assert(not name:match("^worker%.log%.lifetime%-") or leaves[name],"Extra pinned worker lifetime")
    end
    for _,file in ipairs(os.files(path.join(s.logs,"worker.log.lifetime-*"),{hidden=true})) do
        assert(leaves[path.filename(file)],"Extra retained worker lifetime")
    end
end
