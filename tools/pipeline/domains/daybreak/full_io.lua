-- Original fixed Full data lifetime. This is a helper client, never an alternate role launcher.
local pcall=import("lib.lua.pcall",{anonymous=true})
local pipe=import("core.base.pipe",{anonymous=true})
local process=import("core.base.process",{anonymous=true})
local bytes=import("core.base.bytes",{anonymous=true})
-- Only handles returned by the imported sandbox pipe/process constructors.
-- Their close raises on failure and returns nothing; raw close clears cdata.
local function close_wrapped(handle,reason)
    assert(type(handle._close)=="function" and handle:cdata()~=nil,reason)
    local value=handle:close()
    assert(value==nil and handle:cdata()==nil,reason)
end
function open(ctx,e,binding,cwd,deadline)
    assert(ctx.host=="windows" and not ctx.slot and type(binding)=="function","original Windows Full owner required")
    local selected=binding();local ends={};local child;local terminal=false;local stopped=false;local submitted=false;local pending="";local error_pending="";local terminal_code;local transport_unconfirmed=false;local held_io={};local cleanup_end;local output_eof,error_eof=false,false
    local drain=import("pipe_drain",{rootdir=os.scriptdir(),anonymous=true})
    local function child_call(action) return coroutine.wrap(action)() end
    local function pair(mode)
        assert(mode=="BA" or mode=="AB","invalid original stdio pipe mode")
        local r,w=pipe.openpair(mode,8192)
        assert(r and w,"Full pipe acquisition failed")
        table.insert(ends,r);table.insert(ends,w);return r,w
    end
    local input,writer,reader,output,errors,error_writer
    local output_buffer=bytes(4097);local error_buffer=bytes(4097)
    held_io[1]=output_buffer;held_io[2]=error_buffer
    local object={transportBuffers=held_io}
    -- Store genuine ownership before the first fallible start; no observer/review is manufactured.
    assert(not ctx.daybreak_full_custody,"original Full IO owner reused");ctx.daybreak_full_custody=object
    function object.abort()
        if stopped then return true end
        if not cleanup_end then cleanup_end=os.mclock()+2000 end
        assert(os.mclock()<cleanup_end,"Full original cleanup allowance elapsed; custody retained")
        assert(not transport_unconfirmed,"Full original transport completion unresolved; custody retained")
        local cleanup=true
        if child and not terminal then
            local observed,ended,status=pcall(function() return child_call(function() return child:wait(0) end) end)
            if observed and ended==1 then terminal=true;terminal_code=status
            else
                -- A racing original exit can make kill refuse. Still observe
                -- the original wait and independently close every safe endpoint.
                pcall(child.kill,child)
                local waited,state,status=pcall(function() return child_call(function() return child:wait(math.max(0,math.floor(cleanup_end-os.mclock()))) end) end)
                terminal=waited and state==1;terminal_code=status
            end
        end
        if child and terminal then
            local flushed=drain.completion(terminal_code)
            if not flushed then transport_unconfirmed=true;raise("Full original native flush unavailable; custody retained") end
            local streams={{reader=reader,writer=output,buffer=output_buffer,raw=pending,limit=8192,eof=output_eof},
                {reader=errors,writer=error_writer,buffer=error_buffer,raw=error_pending,limit=512,eof=error_eof}}
            drain.after_terminal(streams,function()
                assert(os.mclock()<cleanup_end,"Full cleanup drain deadline")
            end,function(endpoint) close_wrapped(endpoint,"Full terminal endpoint close unresolved") end,flushed)
            pending,error_pending=streams[1].raw,streams[2].raw
            output_eof,error_eof=streams[1].eof,streams[2].eof
        end
        if child then
            if terminal then
                local closed=pcall(function() child_call(function() close_wrapped(child,"Full child close unresolved") end) end);cleanup=cleanup and closed
                if closed then child=nil end
            else cleanup=false end
        end
        if not child then
            for _,endpoint in ipairs(ends) do
                local closed=pcall(function() if endpoint:cdata() then close_wrapped(endpoint,"Full endpoint close unresolved") end end)
                cleanup=cleanup and closed
            end
        end
        if cleanup then for key in pairs(held_io) do held_io[key]=nil end;stopped=true;ctx.daybreak_full_custody=nil end
        assert(cleanup,"Full IO child cleanup unresolved; original ownership retained");return true
    end
    local function budget(until_time)
        assert(not ctx.cancelled() and os.mclock()<math.min(deadline,until_time),"original Full data deadline/cancellation")
    end
    local function send(raw,end_at,reason)
        local original=bytes(raw);held_io[#held_io+1]=original
        assert(writer:write(original,{block=true,timeout=math.max(1,math.floor(end_at-os.mclock()))})==#raw,reason)
    end
    local function receive(until_time)
        budget(until_time)
        if not error_eof then
            local en,detail=errors:read(error_buffer,4097,{block=false})
            assert(type(en)=="number" and not(en<0 and detail~=nil),"Full error stream read failed")
            if en<0 then error_eof=true
            elseif en>0 then error_pending=error_pending..error_buffer:str(1,en);assert(#error_pending<=512,"Full error stream oversized") end
        end
        local ended,status=child_call(function() return child:wait(0) end)
        assert(ended==0 or ended==1,"Full helper observation failed")
        if ended==1 then terminal=true;terminal_code=status;raise("Full helper ended before protocol completion") end
        local n,why=reader:read(output_buffer,4097,{block=false})
        assert(type(n)=="number" and n>=0,"Full data helper closed/refused")
        if n>0 then pending=pending..output_buffer:str(1,n);assert(#pending<=8192,"Full data response oversized") else os.sleep(1) end
    end
    local function line(until_time)
        while not pending:find("\n",1,true) do receive(until_time) end
        local n=pending:find("\n",1,true);local s=pending:sub(1,n-1);pending=pending:sub(n+1);return s
    end
    local vars={};for k,v in pairs(e.envs) do table.insert(vars,k.."="..v) end;table.sort(vars)
    local acquired=pcall(function()
    -- TBox may still use overlapped handles; native stdio adapter owns completion.
    input,writer=pair("BA");reader,output=pair("AB");errors,error_writer=pair("AB")
    child=assert(process.openv(selected.path,{"--full-data"},{curdir=cwd,envs=vars,stdin=input,stdout=output,stderr=error_writer}),"Full child acquisition failed")
    close_wrapped(input,"Full input endpoint close failed")
    -- Retain connected parent server writers until child terminal and drain.
    assert(line(math.min(deadline,os.mclock()+10000))=="ready","original Full data owner not ready")
    end)
    if not acquired then object.abort();raise("original Full data owner preparation failed") end
    function object.submit(raw)
        assert(not submitted and type(raw)=="string" and #raw>0 and #raw<=4096,"original Full request bound/reuse")
        local checked=binding();assert(checked.path==selected.path and checked.sha256==selected.sha256 and checked.receiptSha256==selected.receiptSha256,"original Full helper changed")
        local end_at=math.min(deadline,os.mclock()+10000);budget(end_at)
        local framed="Submit "..#raw.."\n"..raw.."\n"
        send(framed,end_at,"Full request input incomplete")
        assert(line(end_at)=="submitted" and pending=="","Full request publication refused")
        submitted=true;return true
    end
    function object.read_closed(host_closed)
        assert(submitted and host_closed==true and not stopped,"original Host close must precede Full result acquisition")
        local checked=binding();assert(checked.path==selected.path and checked.sha256==selected.sha256 and checked.receiptSha256==selected.receiptSha256,"original Full helper changed")
        local end_at=math.min(deadline,os.mclock()+10000);budget(end_at)
        send("ReadClosed\n",end_at,"Full close request incomplete")
        local length=tonumber(line(end_at):match("^result ([1-9]%d*)$"));assert(length and length<=4096,"Full result bound differs")
        while #pending<length do receive(end_at) end
        assert(#pending==length,"unexpected Full result bytes")
        local raw=pending;pending=""
        local drained="ResultDrained\n"
        send(drained,end_at,"Full result drain acknowledgement incomplete")
        while not terminal do
            budget(end_at)
            -- Keep distinct original storage for each pending read.
            for _,s in ipairs({{reader,output_buffer},{errors,error_buffer}}) do
                local n,detail=s[1]:read(s[2],4097,{block=false})
                if type(n)=="number" and n>0 then
                    if s[1]==reader then pending=pending..output_buffer:str(1,n)
                    else error_pending=error_pending..error_buffer:str(1,n) end
                    assert(#pending<=8192 and #error_pending<=512,"Full terminal bytes oversized")
                end
                assert(type(n)=="number" and not(n<0 and detail~=nil),"Full terminal read failed")
            end
            local ended,status=child_call(function() return child:wait(0) end)
            assert(ended==0 or ended==1,"Full data owner wait failed")
            if ended==1 then terminal=true;terminal_code=status else os.sleep(1) end
        end
        local flushed=drain.completion(terminal_code)
        if not flushed then transport_unconfirmed=true end
        assert(terminal_code==0,"Full data owner terminal missing/refused; custody retained")
        local streams={{reader=reader,writer=output,buffer=output_buffer,raw=pending,limit=8192,eof=output_eof},
            {reader=errors,writer=error_writer,buffer=error_buffer,raw=error_pending,limit=512,eof=error_eof}}
        drain.after_terminal(streams,function() budget(end_at) end,
            function(endpoint) close_wrapped(endpoint,"Full terminal writer close unresolved") end,flushed)
        output_eof,error_eof=streams[1].eof,streams[2].eof
        pending,error_pending=streams[1].raw,streams[2].raw
        assert(pending=="" and error_pending=="","unexpected Full terminal bytes")
        close_wrapped(writer,"Full request completion failed")
        child_call(function() close_wrapped(child,"Full child close unresolved") end);child=nil;for _,endpoint in ipairs(ends) do if endpoint:cdata() then close_wrapped(endpoint,"Full endpoint close unresolved") end end
        for key in pairs(held_io) do held_io[key]=nil end
        stopped=true;ctx.daybreak_full_custody=nil;return raw
    end
    return object
end