-- Original selected helper MUST be terminal with confirmed native flush status.
-- Each pending read keeps its original exclusive buffer through real EOF.
function after_terminal(streams,budget,close,flushed)
    assert(flushed==true,"original native output completion unavailable")
    for _,s in ipairs(streams) do
        assert(type(s.raw)=="string" and #s.raw<=s.limit and s.reader~=s.writer and s.buffer,
            "invalid original drain state")
        -- FlushFileBuffers already transferred all child bytes to the original
        -- reader. Disconnect cannot discard unread pipe data; IOCP completion
        -- bytes remain in the retained reader's OWN unchanged buffer.
        if s.writer:cdata() then close(s.writer) end
    end
    local complete=false
    while not complete do
        budget();complete=true
        for _,s in ipairs(streams) do
            if not s.eof then
                local n,detail=s.reader:read(s.buffer,4097,{block=false})
                assert(type(n)=="number" and not(n<0 and detail~=nil),"original terminal read failed")
                if n<0 then s.eof=true
                else
                    complete=false -- zero is pending, NEVER completed emptiness
                    if n>0 then s.raw=s.raw..s.buffer:str(1,n) end
                    assert(#s.raw<=s.limit,"unexpected original terminal bytes")
                end
            end
        end
        if not complete then os.sleep(1) end
    end
end
-- Protocol status, from the exact independently bound native helper. Ordinary
-- zero or these fixed families are emitted ONLY after both native flushes.
function completion(status)
    local stages={"invocation","entry-write","input-path","input-mode","input-bytes","native-operation",
        "directory-ancestry","directory-descriptor","directory-path-encoding","directory-create","directory-open-validation",
        "directory-open-ancestry","directory-open-encoding","directory-open","directory-metadata","directory-standard-information",
        "directory-expected-descriptor","directory-observed-descriptor","directory-descriptor-comparison","output-bound","output-write",
        "input-length","input-buffer-guard","input-ack-write","input-eof"}
    if status==0 then return true,nil,"zero" end
    if type(status)~="number" or status%1~=0 then return false,nil,"unqualified-terminal" end
    for _,family in ipairs({{40,"native-error-reported",true},{104,"native-error-report-unavailable",true},
        {168,"caught-panic-at-boundary",true},{216,"native-output-flush-unavailable",false}}) do
        if status>=family[1] and status<family[1]+#stages then
            return family[3],stages[status-family[1]+1],family[2]
        end
    end
    return false,nil,"unqualified-terminal"
end
