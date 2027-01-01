-- One planned role input hold over the Full control block. A control has about
-- one second; a complete private verification per operation takes longer than
-- that. Under the window each operation reuses one verification and asks the
-- holder. A lost holder or a changed input refuses. Nothing falls back to the
-- unheld check while the window is open.
--
-- build is domains.build.private_files. verify is one complete binding().
-- open_holder is nil outside offline cases.
-- The holder releases everything after LIFE_MS in launch/native/holder.lua.
local LIFE_MS,MARGIN_MS=300000,60000

function new(build,ctx,e,verify,open_holder)
    local owned
    local window={}
    function window.active()
        if not owned then return false end
        assert(e.role_start==owned,"control window hold ended or replaced")
        return true
    end
    -- A role start would compare or extend the hold, and register() would end it.
    function window.refuse_start()
        assert(not owned,"role start inside the control window")
    end
    -- planned_ms is the block the plan still has to run. times receives when
    -- each step finished, for the run record.
    function window.open(planned_ms,times)
        times=times or {}
        assert(planned_ms+MARGIN_MS<=LIFE_MS,"control block outlasts the role input holder")
        assert(not owned and not e.role_start,"control window needs a free role input hold")
        build.begin_role_start(ctx,e,open_holder)
        -- Without a holder begin_role_start retains nothing and says so quietly.
        assert(e.role_start,"control window needs a role input holder")
        owned=e.role_start
        times.holderReadyMs=os.mclock()
        -- The one complete verification, under the hold.
        verify()
        times.verifiedMs=os.mclock()
    end
    -- Cleanup only: release must end the hold after any refusal.
    function window.drop() owned=nil end
    -- Known limit: a held file changed through a writable mapping made before
    -- the hold is not seen until the complete check here, and never if it is
    -- reverted first.
    function window.close(times)
        times=times or {}
        assert(window.active(),"no open control window")
        times.closingMs=os.mclock()
        -- A change after the last operation is still reported.
        build.confirm_role_start(e)
        owned=nil
        build.end_role_start(e)
        verify()
        times.reverifiedMs=os.mclock()
    end
    return window
end
