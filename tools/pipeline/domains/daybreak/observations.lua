local path_guard=import("path_guard",{rootdir=os.scriptdir(),anonymous=true})
-- Original public observations only. An allocated capture label is not a PID or a gameplay identity.
local bytes=import("core.base.bytes",{anonymous=true})
local pcall=import("lib.lua.pcall",{anonymous=true})
function open(ctx,core,supplied_data)
    local id=import("tools.pipeline.domains.gameplay.session.identity",{rootdir=ctx.root,anonymous=true})
    local data=supplied_data or id.codec(path.join(ctx.root,"tools/pipeline/domains/gameplay"),core)
    local null=import("core.base.json",{anonymous=true}).purenull
    local readers,clients,commits,admissions,links,journal={}, {},{}, {},{},{}
    local function decimal(v) return id.decimal(v) end
    local function natural(v) return type(v)=="number" and v>=0 and v%1==0 and v<=9007199254740991 end
    local function tick(v) assert(natural(v),"invalid original tick");return v end
    local function text_decimal(value,positive)
        assert(type(value)=="string" and value:match("^%d+$"),"malformed original public decimal")
        local digits=value:gsub("^0+","");if digits=="" then digits="0" end
        assert(#digits<=19 and (#digits<19 or digits<="9223372036854775807") and
            (not positive or digits~="0"),"original public decimal outside retained contract")
        return digits
    end
    local function small(value,positive)
        local digits=text_decimal(value,positive);local n=tonumber(digits)
        assert(natural(n) and string.format("%.0f",n)==digits,"original public counter is not lossless")
        return n
    end
    local function ordinary(file)
        assert(type(file)=="string" and path.is_absolute(file) and not file:find("%z"),"nonordinary observation path")
        for part in file:gmatch("[^/\\]+") do assert(part~="." and part~="..","nonordinary observation component") end
        path_guard.check(file,"redirected original observation")
    end
    local function fields(line)
        local out,at={},1
        while true do
            local a,b,key=line:find(" ([a-z][a-z0-9_]*)=",at)
            if not a then break end
            local next_at=line:find(" [a-z][a-z0-9_]*=",b+1)
            assert(out[key]==nil,"duplicate public log field")
            out[key]=line:sub(b+1,next_at and next_at-1 or #line)
            at=next_at or #line+1
        end
        return out
    end
    local function client(line)
        if line:sub(1,19)~="client_observation " then return end
        local f=fields(line)
        local allowed={local_us=true,epoch=true,tick=true,body_id=true,position_mm=true,owner=true,revision=true,contacts=true,baseline=true}
        for key in pairs(f) do assert(allowed[key],"unrelated original client field") end
        for key in pairs(allowed) do assert(f[key]~=nil,"missing original client field") end
        text_decimal(f.local_us,false)
        local epoch=text_decimal(f.epoch,true)
        local body=text_decimal(f.body_id,true)
        local revision=text_decimal(f.revision,false)
        local owner=f.owner:match("^Some%((%d+)%)$")
        assert(owner or f.owner=="None","malformed observed owner")
        if owner then owner=text_decimal(owner,true) end
        local pos=core.decode(f.position_mm,"client position")
        assert(core.is_array(pos) and #pos==3 and (f.baseline=="true" or f.baseline=="false"),"malformed observed state")
        for _,coordinate in ipairs(pos) do
            assert(type(coordinate)=="number" and coordinate%1==0 and coordinate>=-2147483648 and coordinate<=2147483647,
                "malformed original integer position")
        end
        return {tick=tick(small(f.tick,false)),epoch=epoch,bodyId=body,owner=owner,revision=revision,
            contacts=small(f.contacts,false),positionMm=pos,baseline=f.baseline=="true"}
    end
    local function reader(file)
        local r=readers[file]
        if r then return r end
        if not os.isfile(file) then return end
        ordinary(file)
        r={file=assert(io.open(file,"rb")),pending="",line=0,offset=0}
        readers[file]=r;return r
    end
    local function lines(file,consume,closed)
        local r=reader(file);if not r then return false end
        ordinary(file)
        local size=os.filesize(file)
        assert(type(size)=="number" and size>=r.offset and size<=67108864,"original observation truncated or oversized")
        local position=r.file:seek("set",r.offset)
        assert(type(position)=="number" and position==r.offset,"original observation seek failed")
        -- Xmake numeric read is exact-count, not Lua's short-read contract.
        -- Read only the bytes in this observed size snapshot; later append
        -- data remains for the next original scan. Nil is not a silent tail.
        while r.offset<size do
            local count=math.min(8192,size-r.offset)
            local chunk,err=r.file:read(count)
            assert(not err and type(chunk)=="string" and #chunk==count,"original observation read failed")
            r.offset=r.offset+#chunk;assert(r.offset<=67108864,"original observation oversized")
            r.pending=r.pending..chunk
            while true do
                local n=r.pending:find("\n",1,true);if not n then break end
                local raw=r.pending:sub(1,n-1):gsub("\r$","")
                r.pending=r.pending:sub(n+1);r.line=r.line+1
                assert(#raw<=65536,"oversized original observation")
                consume(raw,r.line,file..":"..r.line)
            end
            assert(#r.pending<=65536,"oversized incomplete observation")
        end
        if closed then assert(r.pending=="","incomplete closed observation") end
        return true
    end
    local function source(row,raw,ref)
        assert(row.originalRef==nil and row.originalRaw==nil,"reserved source fields in original native record")
        row.originalRef=ref;row.originalRaw=raw
    end
    local object={data=data,commits=commits,admissions=admissions,links=links,journal=journal,client=client,fields=fields,decimal=decimal}
    function object.authority(record,closed)
        return lines(record.authority,function(raw,n,ref)
            local row=data.decode(raw,"original authority observation")
            source(row,raw,ref)
            if n==1 then
                assert(row.kind=="authorityCapture" and row.schemaVersion==1 and row.runId==record.run and
                    row.sessionId==record.session and row.process==record.identity,"authority capture differs from original Host")
                record.authority_header=row
            elseif row.kind=="end" then
                assert(not record.authority_end and closed and row.complete==true and row.stopComplete==true and row.droppedRecords==0 and
                    row.incompleteTicks==0 and row.attempted==row.written and row.written==n-2,"authority footer incomplete")
                record.authority_end=row
            else
                assert(not record.authority_end and row.sequence==n-1,"original authority sequence gap")
                journal[row.sequence]=row
                if row.kind=="laneCommit" then
                    tick(row.tick);assert(row.snapshotStatus=="observed" and row.snapshot~=null and row.snapshot,
                        "native commit lacks observed canonical state")
                    assert(not commits[row.tick],"duplicate original commit")
                    commits[row.tick]=row;record.latest_tick=row.tick
                elseif row.kind=="admittedPeer" then
                    local key=decimal(row.epoch)
                    assert(not admissions[key],"ambiguous original admission")
                    admissions[key]=row
                elseif row.kind=="appliedLaneInput" then
                    table.insert(links,row)
                end
                if object.on_authority then object.on_authority(row) end
            end
        end,closed)
    end
    function object.capture(record,closed)
        return lines(record.capture,function(raw,n,ref)
            local row=data.decode(raw,"original client capture")
            source(row,raw,ref)
            if n==1 then
                assert(row.kind=="capture" and row.schemaVersion==1 and row.role=="client" and row.runId==record.run and
                    row.sessionId==record.session and row.process==record.identity,"client capture differs from original role")
                record.capture_header=row
            elseif row.kind=="end" then
                assert(not record.capture_end and closed and row.droppedRecords==0 and row.attempted==row.written and row.written==n-2 and row.written>0,"original client capture did not close completely")
                record.capture_end=row
            else assert(not record.capture_end and row.kind~="capture" and row.sequence==n-1,"original client sequence gap or row after footer") end
        end,closed)
    end
    function object.stdout(record,closed)
        local rows=clients[record.role] or {};clients[record.role]=rows
        lines(record.stdout,function(raw,n,ref)
            local sample=client(raw)
            if sample then
                assert(record.capture_header,"client source header not yet retained")
                sample.line=n;sample.originalRef=ref;sample.originalRaw=raw;sample.process=record.identity
                table.insert(rows,sample)
            end
            if raw=="wreckshop server online" then record.online={line=n,originalRef=ref,originalRaw=raw} end
        end,closed)
        return rows
    end
    function object.client_rows(record,closed)
        object.capture(record,closed)
        if not record.capture_header then return end
        return object.stdout(record,closed)
    end
    function object.read_lines(file,consume,closed) return lines(file,consume,closed) end
    function object.close()
        local complete=true
        for _,r in pairs(readers) do
            local ok,result=pcall(r.file.close,r.file)
            if not ok or result~=true then complete=false end
        end
        readers={}
        return complete
    end
    function object.digest(raw) return hash.sha256(bytes.new(raw)):upper() end
    return object
end