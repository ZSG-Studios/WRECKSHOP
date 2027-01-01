-- Offline: only old B of concurrent-same-player, after the Host's replacement
-- record, may quit without a session (WS-216). No process is started.
local LOCAL="client_leave phase=local_exit scope=no_session epoch=none"

function check(ctx)
    local status=import("tools.pipeline.domains.launch.status",{rootdir=ctx.root,anonymous=true})
    local record={variant="concurrent-same-player",epoch=7}
    local function stop(change)
        local c={role="B",mode="Clean",code=0,output={LOCAL},errors={},epoch=7,replaced=record}
        for key,value in pairs(change or {}) do c[key]=value end
        if c.none then c[c.none]=nil end
        return status.stop_failure(c.role,c.mode,c.code,c.output,c.errors,c.epoch,c.replaced)
    end

    local problem,evidence=stop()
    assert(not problem and evidence.verdict=="client-replaced-local-exit" and evidence.epoch==7,
        "replaced old B was refused: " .. tostring(problem))

    local function refused(label,change,expected)
        local problem,evidence=stop(change)
        assert(problem and not evidence,"accepted " .. label)
        assert(not expected or problem==expected,label .. " refused for another reason: " .. problem)
    end
    local mismatch="B leave request does not match the observed epoch"
    -- Order: no record was held when the stop was asked for.
    refused("a quit before the replacement record",{none="replaced"},mismatch)
    refused("client A",{role="A"},"A leave request does not match the observed epoch")
    refused("the replacement client",{role="BClean"},"BClean leave request does not match the observed epoch")
    for _,variant in ipairs({"crash-rejoin-inside-timeout","crash-rejoin-moving-owner"}) do
        refused(variant,{replaced={variant=variant,epoch=7}},mismatch)
    end
    refused("a record of another epoch",{replaced={variant="concurrent-same-player",epoch=8}},mismatch)
    refused("a client with no baseline",{none="epoch"},mismatch)
    refused("a repeated line",{output={LOCAL,LOCAL}},mismatch)
    refused("another local exit line",{output={"client_leave phase=local_exit scope=local epoch=7"}},mismatch)
    refused("no line",{output={}},mismatch)
    refused("a failed exit",{code=1})
    refused("an error line",{errors={"client_leave phase=failed reason=disconnect_timeout epoch=7"}})
    refused("a crash stop",{mode="Crash",code=1})

    -- A client that kept its session still stops by the epoch-bound lines.
    problem,evidence=stop({output={"client_leave phase=requested scope=local epoch=7 tick=9",
        "client_leave phase=disconnected scope=local epoch=7"}})
    assert(not problem and evidence.verdict=="client-local-disconnect","ordinary stop changed: " .. tostring(problem))
    return true
end
