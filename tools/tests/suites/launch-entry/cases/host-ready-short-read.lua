-- Calls the actual original reader; fixture text is never live Host evidence.
function check(ctx,row,spec,work)
    assert(ctx.offline==true and row.id=="host-ready-short-read" and spec.id==row.id and
        spec.kind=="original-host-ready-reader","wrong HostReady reader fixture")
    local opt={rootdir=ctx.root,anonymous=true}
    local data=import("tools.pipeline.core.data",opt)
    local observed=import("tools.pipeline.domains.daybreak.observations",opt).open(ctx,data)
    local pcall=import("lib.lua.pcall",{anonymous=true})
    local marker="wreckshop server online"
    local function original(name,raw)
        local file=path.join(work,name..".log")
        assert(not os.exists(file) and not os.islink(file),"fresh reader fixture required")
        io.writefile(file,raw,{encoding="binary"})
        assert(os.filesize(file)==#raw,"original fixture write incomplete")
        return {role="Host",stdout=file}
    end
    local ok,problem=pcall(function()
        local short=original("short",marker.."\n")
        assert(os.filesize(short.stdout)<8192,"small marker fixture differs")
        observed.stdout(short)
        assert(short.online and short.online.line==1 and short.online.originalRaw==marker and
            short.online.originalRef==short.stdout..":1","small complete HostReady not observed")
        local first=short.online;observed.stdout(short)
        assert(short.online==first,"original HostReady replayed")
        local prefix=string.rep("x",8192-#"wreckshop "-1).."\n"
        local split=original("chunk-split",prefix..marker.."\n")
        observed.stdout(split)
        assert(split.online and split.online.line==2 and split.online.originalRaw==marker and
            split.online.originalRef==split.stdout..":2","chunk-split HostReady not observed")
        local tail=original("incomplete",marker)
        observed.stdout(tail)
        assert(tail.online==nil,"incomplete marker supplied readiness")
        local accepted,reason=pcall(observed.stdout,tail,true)
        assert(not accepted and tostring(reason):find("incomplete closed observation",1,true),
            "closed incomplete marker was not refused")
        local append=assert(io.open(tail.stdout,"ab"));append:write("\n");append:close()
        observed.stdout(tail)
        assert(tail.online and tail.online.line==1 and tail.online.originalRaw==marker and
            tail.online.originalRef==tail.stdout..":1","completed appended marker not observed")
    end)
    local closed=observed.close()
    assert(ok,problem);assert(closed==true,"original fixture readers did not close")
    return {result="pass",smallCompleteMarker=true,chunkSplitMarker=true,incompleteTailNotReady=true,
        incompleteClosedRefused=true,appendedCompletion=true,originalRefs=true,noReplay=true}
end
