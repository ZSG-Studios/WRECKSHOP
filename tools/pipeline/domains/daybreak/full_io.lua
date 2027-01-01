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
    -- Only acknowledged idle command boundaries may close the request writer.
    local command_boundary,write_unconfirmed,closure_unconfirmed=nil,false,false
    local cleanup_stage,first_cleanup_failure="not-entered",nil
    local request_closed,child_closed,endpoints_closed=false,false,false
    local function report_cleanup(status)
        pcall(function()
            if not ctx.launch_record then return end
            ctx.launch_record.fullDataCleanup={schemaVersion=1,clock="xmake-os.mclock-ms",
                status=status,stage=cleanup_stage,firstFailureStage=first_cleanup_failure,
                observedMs=os.mclock(),allowanceEndMs=cleanup_end,allowanceMs=2000,
                commandBoundary=command_boundary or "unavailable",submitted=submitted,
                terminalObserved=terminal,terminalQualified=terminal and drain.completion(terminal_code)==true or false,
                transportUnconfirmed=transport_unconfirmed,writeUnconfirmed=write_unconfirmed,
                closureUnconfirmed=closure_unconfirmed,stdoutEof=output_eof,stderrEof=error_eof,
                stdoutBytes=#pending,stderrBytes=#error_pending,requestClosed=request_closed,
                childClosed=child_closed,endpointsClosed=endpoints_closed}
        end)
    end
    local function cleanup_at(stage) cleanup_stage=stage;report_cleanup("entered") end
    -- Every original close route shares the same first-uncertainty latch.
    local function close_owned(handle,reason,stage,child_handle,if_open)
        local enclosing_stage=cleanup_stage
        cleanup_at(stage)
        local ok,cause=pcall(function()
            if if_open and handle:cdata()==nil then return end
            if child_handle then
                child_call(function() close_wrapped(handle,reason) end)
            else close_wrapped(handle,reason) end
        end)
        if not ok then
            closure_unconfirmed=true
            first_cleanup_failure=first_cleanup_failure or stage
            report_cleanup("retained")
            raise("%s",cause)
        end
        cleanup_stage=enclosing_stage
    end
    local function retain_transport(stage)
        transport_unconfirmed=true
        first_cleanup_failure=first_cleanup_failure or stage
        cleanup_stage=stage;report_cleanup("retained")
    end
    -- Preserve native read results for the original protocol assertions, but
    -- latch faults before they can propagate or later become a clean EOF.
    local function read_owned(stream,buffer,stage)
        assert(not transport_unconfirmed and not write_unconfirmed and not closure_unconfirmed,"Full original IO uncertainty retained")
        local ok,n,detail=pcall(function() return stream:read(buffer,4097,{block=false}) end)
        if not ok or type(n)~="number" or (n<0 and detail~=nil) then
            retain_transport(stage)
            if not ok then raise("%s",n) end
        end
        return n,detail
    end
    -- Save consumed bytes and EOF even if a later drain operation raises.
    local function drain_original(budget,close,flushed)
        local enclosing_stage=cleanup_stage
        cleanup_at("terminal-drain")
        local streams={{reader=reader,writer=output,buffer=output_buffer,raw=pending,limit=8192,eof=output_eof},
            {reader=errors,writer=error_writer,buffer=error_buffer,raw=error_pending,limit=512,eof=error_eof}}
        local ok,cause=pcall(drain.after_terminal,streams,budget,close,flushed)
        pending,error_pending=streams[1].raw,streams[2].raw
        output_eof,error_eof=streams[1].eof,streams[2].eof
        if not ok then retain_transport("terminal-drain");raise("%s",cause) end
        cleanup_stage=enclosing_stage
    end
    local function cleanup_outputs()
        for _,stream in ipairs({{reader,output_buffer,8192},{errors,error_buffer,512}}) do
            local is_output=stream[1]==reader
            if not (is_output and output_eof or not is_output and error_eof) then
                local n,detail=read_owned(stream[1],stream[2],is_output and "cooperative-stdout-read" or "cooperative-stderr-read")
                assert(type(n)=="number" and not(n<0 and detail~=nil),"Full cleanup original stream read failed")
                if n<0 then
                    if is_output then output_eof=true else error_eof=true end
                elseif n>0 then
                    if is_output then pending=pending..stream[2]:str(1,n)
                    else error_pending=error_pending..stream[2]:str(1,n) end
                    assert((is_output and #pending or #error_pending)<=stream[3],"Full cleanup original stream oversized")
                end
            end
        end
    end
    -- Store genuine ownership before the first fallible start; no observer/review is manufactured.
    assert(not ctx.daybreak_full_custody,"original Full IO owner reused");ctx.daybreak_full_custody=object
    local function abort_owned()
        assert(not transport_unconfirmed and not write_unconfirmed and not closure_unconfirmed,"Full original IO uncertainty retained")
        if stopped then return true end
        if not cleanup_end then cleanup_end=os.mclock()+2000 end
        cleanup_at("transport-preconditions")
        assert(os.mclock()<cleanup_end,"Full original cleanup allowance elapsed; custody retained")
        assert(not transport_unconfirmed,"Full original transport completion unresolved; custody retained")
        assert(not write_unconfirmed and not closure_unconfirmed,"Full original write/close completion unresolved; custody retained")
        local cleanup=true
        if child and not terminal then
            cleanup_at("terminal-poll")
            local observed,ended,status=pcall(function() return child_call(function() return child:wait(0) end) end)
            if observed and ended==1 then terminal=true;terminal_code=status
            else
                if (command_boundary=="ready" or command_boundary=="submitted") and writer and input and input:cdata()==nil then
                    cleanup_at("cooperative-request-close")
                    -- An ambiguous close is sticky; never release its original storage.
                    write_unconfirmed=true
                    close_owned(writer,"Full cooperative request close unresolved","cooperative-request-close")
                    request_closed=true;write_unconfirmed=false;command_boundary=nil
                    -- This sublimit leaves the remaining original allowance for disposal.
                    local cooperative_end=math.min(cleanup_end,os.mclock()+1000)
                    cleanup_at("cooperative-terminal-and-output")
                    while not terminal and os.mclock()<cooperative_end do
                        local read_ok=pcall(cleanup_outputs)
                        if not read_ok then transport_unconfirmed=true;raise("Full cooperative output unresolved; custody retained") end
                        local waited,state,code=pcall(function() return child_call(function() return child:wait(0) end) end)
                        if waited and state==1 then terminal=true;terminal_code=code
                        elseif not waited or state~=0 then break
                        else os.sleep(1) end
                    end
                end
                -- A racing original exit can make kill refuse. Still observe
                -- the original wait and independently close every safe endpoint.
                if not terminal then
                    cleanup_at("forced-disposal")
                    pcall(child.kill,child)
                local waited,state,status=pcall(function() return child_call(function() return child:wait(math.max(0,math.floor(cleanup_end-os.mclock()))) end) end)
                    terminal=waited and state==1;terminal_code=status
                end
            end
        end
        if child and terminal then
            cleanup_at("native-flush-qualification")
            local flushed=drain.completion(terminal_code)
            if not flushed then transport_unconfirmed=true;raise("Full original native flush unavailable; custody retained") end
            cleanup_at("terminal-drain")
            drain_original(function()
                assert(os.mclock()<cleanup_end,"Full cleanup drain deadline")
            end,function(endpoint) close_owned(endpoint,"Full terminal endpoint close unresolved","abort-terminal-endpoint-close") end,flushed)
        end
        if child then
            if terminal then
                cleanup_at("child-close")
                local closed=pcall(function() close_owned(child,"Full child close unresolved","abort-child-close",true) end);cleanup=cleanup and closed
                if closed then child=nil;child_closed=true else closure_unconfirmed=true end
            else cleanup=false end
        end
        if not child then
            cleanup_at("endpoint-close")
            for _,endpoint in ipairs(ends) do
                local closed=pcall(function() close_owned(endpoint,"Full endpoint close unresolved","abort-endpoint-close",false,true) end)
                cleanup=cleanup and closed
                if not closed then closure_unconfirmed=true end
            end
            endpoints_closed=cleanup
        end
        if cleanup then
            cleanup_at("ownership-release")
            assert(not transport_unconfirmed and not write_unconfirmed and not closure_unconfirmed,"Full original ownership uncertainty retained")
            for key in pairs(held_io) do held_io[key]=nil end
            stopped=true;ctx.daybreak_full_custody=nil
        end
        assert(cleanup,"Full IO child cleanup unresolved; original ownership retained");return true
    end
    function object.abort()
        local ok,result=pcall(abort_owned)
        if not ok then
            first_cleanup_failure=first_cleanup_failure or cleanup_stage
            report_cleanup("retained")
            raise("%s",result)
        end
        report_cleanup("released")
        return result
    end
    local function budget(until_time)
        assert(not ctx.cancelled() and os.mclock()<math.min(deadline,until_time),"original Full data deadline/cancellation")
    end
    local function send(raw,end_at,reason,stage)
        assert(not stopped and not transport_unconfirmed and not write_unconfirmed and not closure_unconfirmed,"Full original IO uncertainty retained")
        local enclosing_stage=cleanup_stage
        cleanup_stage=stage
        command_boundary=nil;write_unconfirmed=true
        local ok,cause=pcall(function()
            local original=bytes(raw);held_io[#held_io+1]=original
            assert(writer:write(original,{block=true,timeout=math.max(1,math.floor(end_at-os.mclock()))})==#raw,reason)
        end)
        if not ok then
            first_cleanup_failure=first_cleanup_failure or stage
            report_cleanup("retained")
            raise("%s",cause)
        end
        write_unconfirmed=false;cleanup_stage=enclosing_stage
    end
    local function receive(until_time)
        budget(until_time)
        if not error_eof then
            local en,detail=read_owned(errors,error_buffer,"normal-stderr-read")
            assert(type(en)=="number" and not(en<0 and detail~=nil),"Full error stream read failed")
            if en<0 then error_eof=true
            elseif en>0 then error_pending=error_pending..error_buffer:str(1,en);assert(#error_pending<=512,"Full error stream oversized") end
        end
        local ended,status=child_call(function() return child:wait(0) end)
        assert(ended==0 or ended==1,"Full helper observation failed")
        if ended==1 then terminal=true;terminal_code=status;raise("Full helper ended before protocol completion") end
        local n,why=read_owned(reader,output_buffer,"normal-stdout-read")
        if type(n)=="number" and n<0 and why==nil then output_eof=true end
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
    close_owned(input,"Full input endpoint close failed","acquisition-input-close")
    -- Retain connected parent server writers until child terminal and drain.
    assert(line(math.min(deadline,os.mclock()+10000))=="ready","original Full data owner not ready")
    if pending=="" then command_boundary="ready" end
    end)
    if not acquired then object.abort();raise("original Full data owner preparation failed") end
    function object.submit(raw)
        assert(not stopped and not transport_unconfirmed and not write_unconfirmed and not closure_unconfirmed,"Full original IO uncertainty retained")
        assert(not submitted and type(raw)=="string" and #raw>0 and #raw<=4096,"original Full request bound/reuse")
        local checked=binding();assert(checked.path==selected.path and checked.sha256==selected.sha256 and checked.receiptSha256==selected.receiptSha256,"original Full helper changed")
        local end_at=math.min(deadline,os.mclock()+10000);budget(end_at)
        local framed="Submit "..#raw.."\n"..raw.."\n"
        send(framed,end_at,"Full request input incomplete","submit-write")
        assert(line(end_at)=="submitted" and pending=="","Full request publication refused")
        submitted=true;command_boundary="submitted";return true
    end
    function object.read_closed(host_closed)
        assert(not transport_unconfirmed and not write_unconfirmed and not closure_unconfirmed,"Full original IO uncertainty retained")
        assert(submitted and host_closed==true and not stopped,"original Host close must precede Full result acquisition")
        local checked=binding();assert(checked.path==selected.path and checked.sha256==selected.sha256 and checked.receiptSha256==selected.receiptSha256,"original Full helper changed")
        local end_at=math.min(deadline,os.mclock()+10000);budget(end_at)
        send("ReadClosed\n",end_at,"Full close request incomplete","read-closed-write")
        local length=tonumber(line(end_at):match("^result ([1-9]%d*)$"));assert(length and length<=4096,"Full result bound differs")
        while #pending<length do receive(end_at) end
        assert(#pending==length,"unexpected Full result bytes")
        local raw=pending;pending=""
        local drained="ResultDrained\n"
        send(drained,end_at,"Full result drain acknowledgement incomplete","result-drained-write")
        while not terminal do
            budget(end_at)
            -- Keep distinct original storage for each pending read.
            for _,s in ipairs({{reader,output_buffer},{errors,error_buffer}}) do
                local is_output=s[1]==reader
                if not (is_output and output_eof or not is_output and error_eof) then
                    local n,detail=read_owned(s[1],s[2],is_output and "terminal-stdout-read" or "terminal-stderr-read")
                    if type(n)=="number" and n>0 then
                        if is_output then pending=pending..output_buffer:str(1,n)
                        else error_pending=error_pending..error_buffer:str(1,n) end
                        assert(#pending<=8192 and #error_pending<=512,"Full terminal bytes oversized")
                    end
                    assert(type(n)=="number" and not(n<0 and detail~=nil),"Full terminal read failed")
                    if n<0 then
                        if is_output then output_eof=true else error_eof=true end
                    end
                end
            end
            local ended,status=child_call(function() return child:wait(0) end)
            assert(ended==0 or ended==1,"Full data owner wait failed")
            if ended==1 then terminal=true;terminal_code=status else os.sleep(1) end
        end
        local flushed=drain.completion(terminal_code)
        if not flushed then transport_unconfirmed=true end
        assert(terminal_code==0,"Full data owner terminal missing/refused; custody retained")
        drain_original(function() budget(end_at) end,
            function(endpoint) close_owned(endpoint,"Full terminal writer close unresolved","normal-terminal-writer-close") end,flushed)
        assert(pending=="" and error_pending=="","unexpected Full terminal bytes")
        close_owned(writer,"Full request completion failed","normal-request-close")
        request_closed=true
        close_owned(child,"Full child close unresolved","normal-child-close",true);child=nil;child_closed=true
        for _,endpoint in ipairs(ends) do close_owned(endpoint,"Full endpoint close unresolved","normal-endpoint-close",false,true) end;endpoints_closed=true
        assert(not transport_unconfirmed and not write_unconfirmed and not closure_unconfirmed,"Full original ownership uncertainty retained")
        for key in pairs(held_io) do held_io[key]=nil end
        stopped=true;ctx.daybreak_full_custody=nil;return raw
    end
    return object
end
