-- Only lifecycle boundaries belong here. The selected provider still owns all
-- plan steps, observations, deadlines and protected controls between boundaries.
local function start(role,attempt,channel) return {"start",role,attempt,channel} end
local function stop(role,mode) return {"stop",role,mode or "Clean"} end
local function wait(role,name) return {"barrier",role,name} end

local host,ready,a = start("Host",1),wait("Host","host-ready"),start("A",1)
local leave_a,leave_host = stop("A"),stop("Host")
local ordinary = {host,a,start("B",1),stop("B"),leave_a,leave_host}
local paired = {
    host,a,start("B",1),{"paired-ready"},{"connect-ready","A"},{"connect-ready","B"},
    stop("B"),leave_a,leave_host
}
local selected = {
    host,ready,wait("Host","supplemental-host-bound"),a,wait("A","supplemental-a-baseline"),
    wait("A","supplemental-a-owned"),start("B",1),wait("B","supplemental-b-baseline"),
    wait("Host","supplemental-drain"),stop("B"),leave_a,leave_host
}
local baseline = wait("B","variant-original-first-baseline")
local original = wait("B","original-holds-after-entry")
local frame = wait("BClean","replacement-attempt")
local joined = wait("BClean","replacement-first-baseline")

local orders = {
    EarlyMovement = ordinary, OfflineLocal = ordinary, LaneLimit = ordinary, Steady = ordinary,
    GameplayZero = selected, GameplayImpaired = selected,
    ContactDenial = {host,ready,a,wait("A","contact-a-owned"),start("B",1),stop("B"),leave_a,leave_host},
    H11 = {host,a,leave_a,leave_host},
    -- The only order without a Host (WS-184): one client quits while connecting.
    PendingConnection = {a,leave_a},
    Full = {
        host,ready,start("Blank",1),wait("Blank","blank-menu-camera"),stop("Blank"),
        a,wait("A","a-exit"),start("B",1),wait("B","b-first-join"),
        wait("Host","fresh-worker-control"),stop("B"),wait("Host","b-clean-away"),
        start("BClean",2,"live-crash-second"),wait("BClean","b-clean-rejoin"),
        wait("Host","b-holds-before-crash"),stop("BClean","Crash"),wait("Host","b-crash-away"),
        start("BCrash",3),wait("BCrash","b-crash-rejoin"),stop("BCrash"),leave_a,leave_host
    },
    Protocol = {
        host,ready,a,wait("A","a-exit"),start("Incompatible",1,"live-candidate"),
        wait("Incompatible","protocol-refusal"),stop("Incompatible","CleanIfRunning"),
        wait("Host","protocol-host-after"),wait("A","protocol-a-after"),
        start("B",2),wait("B","b-first-join"),stop("B"),leave_a,leave_host
    }
}
local crash_rejoin = {
    host,ready,a,wait("A","variant-a-first-baseline"),start("B",1,"live-crash-original"),baseline,original,stop("B","Crash"),
    start("BClean",2,"live-replacement"),frame,wait("Host","replacement-retired-old-peer-before-timeout"),
    joined,wait("BClean","replacement-moves-once"),stop("BClean"),leave_a,leave_host
}
local variants = {
    ["crash-rejoin-inside-timeout"] = crash_rejoin,
    ["crash-rejoin-moving-owner"] = crash_rejoin,
    ["concurrent-same-player"] = {
        host,ready,a,wait("A","variant-a-first-baseline"),start("B",1,"live-overlap"),baseline,original,
        start("BClean",2,"live-replacement"),
        frame,wait("Host","overlap-retired-old-generation"),joined,wait("Host","single-generation-effect"),
        wait("BClean","variant-replacement-final-recipient"),stop("B","CleanIfRunning"),stop("BClean"),leave_a,leave_host
    }
}

function bind(input,paired_readiness)
    local order = orders[input.mode]
    if paired_readiness then
        assert(paired_readiness == true and input.mode == "EarlyMovement","Unexpected paired readiness order")
        order = paired
    end
    if input.mode == "RejoinVariant" then order = variants[input.variant] end
    assert(order,"No reviewed role order")
    local index,busy = 1,false
    local function perform(kind,role,value,action)
        local step = order[index]
        assert(not busy,"Unfinished role operation")
        busy = true
        assert(step and kind == step[1] and role == step[2] and value == step[3],
               "Unexpected role operation or attempt")
        local result = action(role,value,step[4])
        index,busy = index+1,false
        return result
    end
    return perform,function() return not busy and index == #order+1 end
end
