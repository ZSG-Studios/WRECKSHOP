local guard=import("path_guard",{rootdir=os.scriptdir(),anonymous=true})
function open(ctx,e,records,requests,run,captures,budget,ops)
    local core=import("tools.pipeline.core.data",{rootdir=ctx.root,anonymous=true})
    local state={};local both=false;local next_role="A"
    local function original(role)
        budget();ops.check()
        local r=assert(records[role]);local q=assert(requests[role])
        assert(r.attempt==1 and q.envs.WRECKSHOP_PAIRED_READY=="EarlyMovement:"..role and
            q.trace==r.capture and q.envs.WRECKSHOP_LIVE_TRACE==q.trace and
            q.trace==path.join(ctx.work_dir,role..".trace.jsonl") and path.is_absolute(q.trace) and
            q.envs.WRECKSHOP_LIVE_RUN_ID==tostring(run) and q.envs.WRECKSHOP_LIVE_SESSION_ID==tostring(run) and
            q.envs.WRECKSHOP_LIVE_PROCESS_ID==tostring(captures[role]) and
            type(r.pid)=="number" and r.pid>0 and r.pid%1==0,"paired original role binding differs")
        local running=core.read(path.join(r.directory,"running.json"))
        assert(running.schema==1 and running.pid==r.pid and running.capture==r.native_capture and
            not os.exists(path.join(r.directory,"exit.json")) and
            not os.exists(path.join(r.directory,"terminal.json")),"paired original child no longer live")
        local raw=string.format("v1 %.0f %.0f %s 1 %.0f %.0f",run,run,role,captures[role],r.pid)
        return r,q,raw
    end
    local function marker(role,suffix,optional)
        local r,q,expected=original(role)
        local file=q.trace..suffix;guard.check(file,"paired marker redirected")
        if not os.exists(file) and optional then return end
        assert(os.isfile(file) and not os.islink(file) and os.filesize(file)==#expected,
            "paired original marker missing or malformed")
        assert(io.readfile(file,{encoding="binary"})==expected,"paired original marker identity differs")
        return {path=path.relative(file,ctx.work_dir):gsub("\\","/"),sha256=hash.sha256(file):upper()}
    end
    local object={}
    function object.ready()
        assert(not both,"paired readiness reused")
        while true do
            local count=0
            for _,role in ipairs({"A","B"}) do
                local _,q=original(role)
                assert(not os.exists(q.trace..".release") and not os.exists(q.trace..".connecting"),
                    "paired admission occurred before release")
                local found=marker(role,".ready",true)
                if found then
                    if state[role] then assert(state[role].sha256==found.sha256,"original readiness rebound") end
                    state[role]=found;count=count+1
                end
            end
            if count==2 then both=true;return true end
            os.sleep(25)
        end
    end
    function object.prepare(role)
        assert(both and state[role] and not state[role].prepared,"paired preparation reused")
        local timing={enteredMs=os.mclock(),status="entered"}
        state[role].preparation=timing
        local _,q,raw=original(role)
        assert(marker(role,".ready").sha256==state[role].sha256,"paired readiness changed before preparation")
        local file=q.trace..".release";local pending=file..".pending"
        for _,f in ipairs({file,pending,q.trace..".connecting"}) do
            guard.check(f,"paired preparation redirected")
            assert(not os.exists(f),"preserving prior paired preparation")
        end
        -- Inert bytes only: the client observes ONLY the literal .release.
        -- No request, token or connecting authorization is published here.
        io.writefile(pending,raw,{encoding="binary"})
        assert(io.readfile(pending,{encoding="binary"})==raw,"paired preparation differs")
        state[role].prepared={pending=pending,raw=raw,sha256=hash.sha256(pending):upper()}
        timing.returnedMs=os.mclock();timing.status="returned"
        ctx.launch_record.daybreakPairedReadyPreparation={schemaVersion=1,A=state.A.preparation,B=state.B.preparation}
        return true
    end
    function object.before_issue(role)
        assert(both and role==next_role and state[role] and not state[role].issued,
            "paired original release order or occurrence differs")
        local _,q=original(role)
        assert(marker(role,".ready").sha256==state[role].sha256 and
            not os.exists(q.trace..".release") and not os.exists(q.trace..".connecting"),
            "paired original ready state changed before issue")
        state[role].issued=true -- single attempt even if later original issue fails
        return true
    end
    function object.release(role)
        assert(both and role==next_role and state[role].issued and not state[role].release,
            "paired release reused")
        local _,q,raw=original(role)
        assert(marker(role,".ready").sha256==state[role].sha256,"paired readiness changed")
        local prepared=assert(state[role].prepared,"paired original preparation missing")
        local file=q.trace..".release";local pending=file..".pending"
        assert(prepared.pending==pending and prepared.raw==raw,"paired prepared identity changed")
        guard.check(pending,"paired pending publication redirected")
        assert(os.isfile(pending) and not os.islink(pending),"paired pending publication missing")
        for _,f in ipairs({file,q.trace..".connecting"}) do
            guard.check(f,"paired publication redirected")
            assert(not os.exists(f),"preserving prior paired publication")
        end
        -- publish freshly hashes the pending bytes against the original prepared
        -- digest, verifies its atomic copy and reads back the actual release.
        local sha=prepared.sha256
        budget();ops.check()
        e.files.publish(pending,file,sha)
        state[role].release={path=path.relative(file,ctx.work_dir):gsub("\\","/"),sha256=sha}
        local connecting
        repeat
            connecting=marker(role,".connecting",true)
            if not connecting then budget();ops.check();os.sleep(25) end
        until connecting
        -- Retain the first actual fully verified acknowledgement, rather than
        -- discard it and perform a duplicate immediate read/owner poll.
        state[role].connecting=connecting
        next_role=role=="A" and "B" or "closed"
        ctx.launch_record.daybreakPairedReady={schemaVersion=1,A=state.A,B=state.B,
            status=next_role=="closed" and "both-connecting-observed" or "A-connecting-observed"}
        return true
    end
    return object
end
