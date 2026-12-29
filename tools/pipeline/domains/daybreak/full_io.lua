-- Original fixed Full data lifetime. This is a helper client, never an alternate role launcher.
local pcall=import("lib.lua.pcall",{anonymous=true})
local pipe=import("core.base.pipe",{anonymous=true})
local process=import("core.base.process",{anonymous=true})
local bytes=import("core.base.bytes",{anonymous=true})
function open(ctx,e,binding,cwd,deadline)
    assert(ctx.host=="windows" and not ctx.slot and type(binding)=="function","original Windows Full owner required")
    local selected=binding();local ends={};local child;local terminal=false;local stopped=false;local submitted=false;local pending=""
    local function pair() local r,w=pipe.openpair("AA",8192);table.insert(ends,r);table.insert(ends,w);return r,w end
    local input,writer,reader,output,errors,error_writer
    local object={}
    -- Store genuine ownership before the first fallible start; no observer/review is manufactured.
    assert(not ctx.daybreak_full_custody,"original Full IO owner reused");ctx.daybreak_full_custody=object
    function object.abort()
        if stopped then return true end
        local cleanup=true
        if child and not terminal then
            local observed,ended=pcall(child.wait,child,0)
            if observed and ended==1 then terminal=true
            else
                -- A racing original exit can make kill refuse. Still observe
                -- the original wait and independently close every safe endpoint.
                pcall(child.kill,child)
                local waited,state=pcall(child.wait,child,2000)
                terminal=waited and state==1
            end
        end
        if child then
            if terminal then
                local closed=pcall(child.close,child);cleanup=cleanup and closed
                if closed then child=nil end
            else cleanup=false end
        end
        if not child then
            for _,endpoint in ipairs(ends) do
                local closed=pcall(function() if endpoint:cdata() then endpoint:close() end end)
                cleanup=cleanup and closed
            end
        end
        if cleanup then stopped=true;ctx.daybreak_full_custody=nil end
        assert(cleanup,"Full IO child cleanup unresolved; original ownership retained");return true
    end
    local function budget(until_time)
        assert(not ctx.cancelled() and os.mclock()<math.min(deadline,until_time),"original Full data deadline/cancellation")
    end
    local function receive(until_time)
        budget(until_time);local b=bytes(4097);local n,why=reader:read(b,4097,{block=false})
        assert(type(n)=="number" and n>=0,"Full data helper closed/refused")
        if n>0 then pending=pending..b:str(1,n);assert(#pending<=8192,"Full data response oversized") else os.sleep(1) end
    end
    local function line(until_time)
        while not pending:find("\n",1,true) do receive(until_time) end
        local n=pending:find("\n",1,true);local s=pending:sub(1,n-1);pending=pending:sub(n+1);return s
    end
    local vars={};for k,v in pairs(e.envs) do table.insert(vars,k.."="..v) end;table.sort(vars)
    local acquired=pcall(function()
    input,writer=pair();reader,output=pair();errors,error_writer=pair()
    child=process.openv(selected.path,{"--full-data"},{curdir=cwd,envs=vars,stdin=input,stdout=output,stderr=error_writer})
    input:close();output:close();error_writer:close()
    assert(line(math.min(deadline,os.mclock()+10000))=="ready","original Full data owner not ready")
    end)
    if not acquired then object.abort();raise("original Full data owner preparation failed") end
    function object.submit(raw)
        assert(not submitted and type(raw)=="string" and #raw>0 and #raw<=4096,"original Full request bound/reuse")
        local checked=binding();assert(checked.path==selected.path and checked.sha256==selected.sha256 and checked.receiptSha256==selected.receiptSha256,"original Full helper changed")
        local end_at=math.min(deadline,os.mclock()+10000);budget(end_at)
        local framed="Submit "..#raw.."\n"..raw.."\n"
        assert(writer:write(framed,{block=true,timeout=math.max(1,math.floor(end_at-os.mclock()))})==#framed,"Full request input incomplete")
        assert(line(end_at)=="submitted" and pending=="","Full request publication refused")
        submitted=true;return true
    end
    function object.read_closed(host_closed)
        assert(submitted and host_closed==true and not stopped,"original Host close must precede Full result acquisition")
        local checked=binding();assert(checked.path==selected.path and checked.sha256==selected.sha256 and checked.receiptSha256==selected.receiptSha256,"original Full helper changed")
        local end_at=math.min(deadline,os.mclock()+10000);budget(end_at)
        assert(writer:write("ReadClosed\n",{block=true,timeout=math.max(1,math.floor(end_at-os.mclock()))})==11,"Full close request incomplete");writer:close()
        local length=tonumber(line(end_at):match("^result ([1-9]%d*)$"));assert(length and length<=4096,"Full result bound differs")
        while #pending<length do receive(end_at) end
        assert(#pending==length,"unexpected Full result bytes")
        local raw=pending;pending=""
        local buffer=bytes(4097);local eof=false;local error_eof=false
        while not eof or not error_eof do
            budget(end_at)
            for _,pairing in ipairs({{reader,"out"},{errors,"err"}}) do
                local n,detail=pairing[1]:read(buffer,4097,{block=false})
                assert(type(n)=="number" and not(n<0 and detail~=nil) and n<=0,"unexpected Full terminal output")
                if n<0 then if pairing[2]=="out" then eof=true else error_eof=true end end
            end
            os.sleep(1)
        end
        local ended,code=child:wait(math.max(0,math.floor(end_at-os.mclock())))
        if ended==1 then terminal=true end
        assert(terminal and code==0,"Full data owner terminal missing/refused")
        child:close();child=nil;for _,endpoint in ipairs(ends) do if endpoint:cdata() then endpoint:close() end end
        stopped=true;ctx.daybreak_full_custody=nil;return raw
    end
    return object
end