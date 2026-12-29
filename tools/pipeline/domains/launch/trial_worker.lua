-- The trial identity comes from the accepted Host. Only the original Host
-- child handles supply process times, actual exit and lifetime references.
local lifetimes = import("worker_lifetimes",{rootdir=os.scriptdir(),anonymous=true})
local trial = {rootdir=path.join(os.scriptdir(),"../gameplay/trial"),anonymous=true}
local common = import("common",trial)
local disk = import("disk",trial)
local bytes = import("core.base.bytes",{anonymous=true})

local function worker_log(file,sha,observed,data)
    local raw = io.readfile(file,{encoding="binary"})
    assert(#raw <= 67108864 and raw:sub(-1) == "\n" and hash.sha256(bytes.new(raw)):upper() == sha,
           "Incomplete or changed selected Worker log")
    local rows = {}
    for line in raw:gmatch("([^\n]*)\n") do
        assert(#line > 0 and #line <= 65536,"Invalid selected Worker record")
        local row = data.decode(line,"selected Worker record")
        assert(data.is_object(row) and row.schemaVersion == 1 and row.pid == observed.pid and
               row.incarnation == observed.incarnation,"Selected Worker log belongs to a different process")
        rows[#rows+1] = row
    end
    local completed,reason = disk.worker_rows(common,observed,rows)
    assert(completed and #completed > 0,reason or "Missing selected Worker completions")
end

function bind(data,root,host,source,verify_file)
    local worker,original = source.worker,source.records[1]
    assert(host and host.role == "Host" and host.directory == "Host" and host.attempt == 1 and
           host.closed == true and host.code == 0 and host.pid == original.pid and host.capture == original.capture and
           host.startedAt == original.startedAt and host.exitedAt == original.exitedAt and
           host.terminal_sha256:upper() == original.terminalSha256 and
           (original.birthId == nil or original.birthId == host.birthId) and
           (original.exitTime == nil or original.exitTime == host.exitTime),
           "Selected Worker lacks the original acquired Host")
    local native = lifetimes.read(root,host,data)
    local row = native.processes[1]
    assert(#native.processes == 1 and row.incarnation == 1 and row.exitCode == 0 and row.exitCode == worker.exit and
           row.parentBirthId == host.birthId and (worker.parentBirthId == nil or worker.parentBirthId == row.parentBirthId) and
           (worker.exitTime == nil or worker.exitTime == row.exitTime) and
           (worker.lifetime == nil or common.equal(worker.lifetime,row)) and
           source.originals[row.sourceLeaf] == row.sha256,
           "Selected trial requires one original pinned clean Worker lifetime")
    for _,key in ipairs({"pid","birthId","parentPid","incarnation","sourceId","startSequence","exitSequence",
                         "startedRef","exitedRef","startedAt","exitedAt"}) do
        assert(worker[key] == row[key],"Selected original Worker differs in " .. key)
    end
    local log = path.join(root,"worker.log")
    local function recheck()
        verify_file(log,worker.sha256)
        assert(common.equal(native,lifetimes.read(root,host,data)),
               "Original selected Worker lifetime inventory changed")
    end
    verify_file(log,worker.sha256)
    worker_log(log,worker.sha256,row,data)
    return common.clone(worker,{lifetime=row,parentBirthId=row.parentBirthId,exitTime=row.exitTime}),recheck
end
