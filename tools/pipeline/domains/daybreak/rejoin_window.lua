-- RejoinVariant only. Moves the complete input check, the engine comparison and
-- the ticket read out of the replacement window. Everything the replacement
-- loads is held, without write or delete sharing, from before B's complete
-- check until the replacement's confirmed stop.
-- Design: compare-outside-window.md draft 2, ticket-hold-review.md.

-- A release point that names no role, so no role start's registration releases.
local THROUGH="BClean-stopped"

-- idle -> held -> verified -> compared -> armed -> replaced -> stopped -> closed
function open(private_build,e,mode)
    assert(mode=="RejoinVariant","replacement window outside RejoinVariant")
    local state,start,ticket="idle",nil,nil
    local function expect(wanted)
        assert(state==wanted,"replacement window order differs")
    end
    local function same()
        assert(start and e.role_start==start and not start.lost,"replacement window hold ended or replaced")
        private_build.confirm_role_start(e)
    end
    local object={through=THROUGH}
    -- In B's request. `inputs` are {kind,path} rows of the native holder. The
    -- ticket is held with them and read by `read` only after the holder answered.
    function object.hold(inputs,file,read)
        expect("idle")
        start=e.role_start
        assert(start and start.common and not start.lost,"replacement window needs a role input holder")
        assert(file and read,"replacement window needs its ticket")
        for _,input in ipairs(inputs) do
            if not start.seen[input[2]] then
                start.holder.hold(input[1],input[2])
                start.seen[input[2]]=true
            end
        end
        start.holder.hold("file",file)
        start.seen[file]=true
        -- hold only sends. No input is read before the holder answers for all.
        same()
        read(file)
        ticket=file
        state="held"
    end
    -- The one input verification entry. `cheap` is every check but the stage.
    function object.verify(cheap,full)
        if state=="armed" then same();cheap();return nil end
        local checked=full()
        -- B's own complete check, run under the hold just taken.
        if state=="held" then same();state="verified" end
        return checked
    end
    -- After B's registration, before +94. `check` is a role check, which runs the
    -- engine and source comparison while the flag is set.
    function object.compare(check)
        assert(state=="verified","replacement window has no completed verification")
        same()
        start.compare=true
        check()
        assert(not start.compare,"replacement window comparison did not run")
        same()
        state="compared"
    end
    -- In BClean's request, after begin_start and before its role check.
    function object.arm()
        assert(state=="compared","replacement window has no completed comparison")
        same()
        -- Compared above under this hold. The closing checks compare again.
        start.compare=nil
        state="armed"
    end
    -- Only the armed replacement, and only the exact path held and read, may
    -- skip its start read.
    function object.ticket_read(file)
        if state~="armed" or file~=ticket then return false end
        same()
        return true
    end
    function object.disarm()
        expect("armed");same()
        state="replaced"
    end
    -- After the replacement's stop is confirmed: ask once more, then release.
    -- `release` is the connection's, which keeps a failed close.
    function object.stopped(release)
        expect("replaced");same()
        state="stopped"
        release()
    end
    -- After the closing complete checks returned.
    function object.close()
        expect("stopped")
        state="closed"
        return {schemaVersion=1,comparisonMoved=true,before="same",after="same",
            limits={"a change that the watches miss and that is undone before the closing check is not seen",
                "a writable mapping made before the hold is not refused by it",
                "files a client opens outside its role folder and the stage are not held"}}
    end
    return object
end
