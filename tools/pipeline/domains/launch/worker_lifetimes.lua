-- Public observations of the Host's own Child handles. The launcher acquired
-- the Host independently. Neither the journal nor a log name can supply a PID.
local bytes = import("core.base.bytes",{anonymous=true})

-- Public pure consistency predicate also used by the focused source cases.
function retained_pair(raw, pin)
    assert(type(raw)=="string" and type(pin)=="string","Missing retained worker bytes or pin")
    local first,last=raw:match("^([^\r\n]+)\n([^\r\n]+)\n$")
    assert(first and last and hash.sha256(bytes.new(raw)):upper()==pin,
        "Incomplete or changed worker observation")
    return first,last
end
local function positive(v)
    return type(v) == "number" and v >= 1 and v <= 9007199254740991 and v % 1 == 0
end

-- Convert only whole seconds to a Lua number. Preserve the seven FILETIME
-- fractional digits exactly, including observations in the same millisecond.
local function utc(token)
    assert(type(token) == "string" and #token >= 18 and #token <= 19 and token:match("^[1-9]%d*$"),
        "Invalid native FILETIME")
    local seconds = tonumber(token:sub(1,-8)) - 11644473600
    assert(seconds >= 0 and seconds < 253402300800,"Invalid native observation time")
    return os.date("!%Y-%m-%dT%H:%M:%S",seconds) .. "." .. token:sub(-7) .. "Z"
end

local function read_pair(file,host,data)
    assert(os.isfile(file) and not os.islink(file),"Missing original worker observation")
    local leaf, pin = path.filename(file), hash.sha256(file):upper()
    local raw = io.readfile(file,{encoding="binary"})
    local first,last = retained_pair(raw,pin)
    assert(hash.sha256(file):upper() == pin,"Incomplete or changed worker observation")
    local a,b = data.decode(first,leaf),data.decode(last,leaf)
    for _,k in ipairs({"schema","sourceId","pid","birthId","incarnation","parentPid","parentBirthId"}) do
        assert(a[k] == b[k],"Original worker observation pair differs")
    end
    assert(a.schema == 1 and a.event == "started" and b.event == "exited" and
        a.parentPid == host.pid and a.parentBirthId == host.birthId and
        a.sourceId == "windows-host-"..string.format("%.0f",host.pid).."-"..host.birthId and
        positive(a.pid) and a.pid <= 4294967295 and a.pid ~= host.pid and positive(a.incarnation) and
        leaf == "worker.log.lifetime-"..string.format("%.0f",a.incarnation)..".jsonl" and
        a.startedRef == leaf.."#1" and b.exitedRef == leaf.."#2" and
        positive(a.startSequence) and positive(b.exitSequence) and a.startSequence < b.exitSequence and
        type(b.exitCode) == "number" and b.exitCode % 1 == 0 and b.exitCode >= -2147483648 and b.exitCode <= 2147483647,
        "Original worker observation lacks a matching Host, birth or exit")
    local started,exited = utc(a.birthId),utc(b.exited)
    assert(host.startedAt <= started and started < exited and exited <= host.exitedAt,
        "Worker lifetime outside original Host")
    return {pid=a.pid,birthId=a.birthId,incarnation=a.incarnation,parentPid=a.parentPid,parentBirthId=a.parentBirthId,
        sourceId=a.sourceId,startSequence=a.startSequence,exitSequence=b.exitSequence,startedRef=a.startedRef,
        exitedRef=b.exitedRef,exitCode=b.exitCode,startedAt=started,exitedAt=exited,exitTime=b.exited,
        sourceLeaf=leaf,sha256=pin}
end

function read(root,host,data)
    assert(host.role == "Host" and host.closed == true and positive(host.pid) and
        host.startedAt == utc(host.birthId) and host.exitedAt == utc(host.exitTime),"Missing native Host lifetime")
    local exit = path.join(root,"Host","exit.json")
    assert(hash.sha256(exit):upper() == host.exitSha256 and not os.islink(exit),"Host exit changed")
    local marker = data.read(exit)
    assert(marker.capture == host.capture and marker.pid == host.pid and marker.birthId == host.birthId and
        marker.exitTime == host.exitTime and marker.code == host.code,"Different original Host")
    local err = io.readfile(path.join(root,"Host","stderr.log"),{encoding="binary"})
    assert(err and not err:find("worker_lifetime_unavailable",1,true),"Incomplete worker lifetime producer")
    local rows,seen = data.array(),{}
    for _,file in ipairs(os.files(path.join(root,"worker.log.lifetime-*"),{hidden=true})) do
        local row = read_pair(file,host,data)
        assert(not seen[row.incarnation],"Duplicate observed worker incarnation")
        seen[row.incarnation] = true
        table.insert(rows,row)
    end
    assert(#rows > 0,"Missing independent native worker observations")
    table.sort(rows,function(a,b) return a.startSequence < b.startSequence end)
    for i,row in ipairs(rows) do
        assert(row.startSequence == 2*i-1 and row.exitSequence == 2*i,
            "Incomplete or overlapping worker observation stream")
    end
    return {host={pid=host.pid,birthId=host.birthId},processes=rows}
end

-- Join the public observation to the provider's independently pinned rows.
-- Only the provider can qualify a Full interruption.
function publish(root,host,retained,data)
    local native = read(root,host,data)
    local rows,index,losses = data.array(),{},{}
    local owner = assert(retained.workerHost,"Missing provider Host identity")
    assert(owner.pid == host.pid and owner.birthId == host.birthId and owner.nativeCapture == host.capture and
        owner.identity == host.identity and retained.records.Host.birthId == host.birthId,
        "Provider did not observe this Host birth")
    for _,r in ipairs(assert(retained.workerLifetimes)) do
        assert(not index[r.incarnation],"Repeated original worker")
        index[r.incarnation] = r
    end
    for _,r in ipairs(assert(retained.qualifiedWorkerLifetimes)) do
        assert(retained.mode == "Full" and not losses[r.incarnation] and r.exitCode ~= 0 and
            type(r.qualificationRef) == "string" and type(r.lostRef) == "string",
            "Unexpected worker interruption qualification")
        losses[r.incarnation] = r
    end
    for _,row in ipairs(native.processes) do
        local r = assert(index[row.incarnation],"Unmatched launcher worker observation")
        local loss = losses[row.incarnation]
        for _,k in ipairs({"pid","birthId","parentPid","parentBirthId","sourceId","startSequence",
            "exitSequence","startedRef","exitedRef","exitCode","sha256"}) do
            assert(row[k] == r[k],"Original worker lifetime differs")
        end
        assert(r.source == path.join(root,row.sourceLeaf) and r.exited == row.exitTime and
            ((row.exitCode == 0 and not loss) or
             (loss and loss.sha256 == row.sha256 and loss.pid == row.pid and loss.birthId == row.birthId and
              loss.exitCode == row.exitCode and r.qualificationRef == loss.qualificationRef and r.lostRef == loss.lostRef)),
            "Worker exit is not bound to the original disposition")
        index[row.incarnation],losses[row.incarnation] = nil,nil
        table.insert(rows,{role="Worker",hostPid=host.pid,pid=row.pid,incarnation=row.incarnation,
            identity=data.decode(row.birthId,"worker birth token"),birthId=row.birthId,parentBirthId=host.birthId,
            startedAt=row.startedAt,exitedAt=row.exitedAt,exit=row.exitCode,log="worker.log",
            stop=loss and "deliberate-interruption" or "Clean",lifetime=row})
    end
    assert(table.empty(index) and table.empty(losses),"Missing original worker observation")
    return rows
end
