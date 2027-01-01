-- The steady two-client run (WS-063) with Server's WS-090 handoffs, taken from
-- Server.md "WS-090 steady two-client assertions". All ticks below are offsets
-- from the plan anchor. No fault, rejoin, frame control or framebuffer.
local LEAD,STOP,LAST_COMMIT = 2700,4800,4557
local PHASES = {
    {"A",0,642},{"B",643,1285},{"A",1285,1927},{"B",1928,2570},
    {"A",2570,3212},{"B",3213,3855},{"A",3855,4497}
}

function anchor_lead() return LEAD end
function stop_offset() return STOP end

-- 641 Moves in each phase, so movement covers the measured window to anchor+4500:
-- 16 times 20 right and 20 left, then one more, right on odd phases and left on
-- even ones. The route stays from -100 mm to 110 mm.
local function direction(i,phase)
    if i < 640 then return i % 40 < 20 and "right" or "left" end
    return phase % 2 == 1 and "right" or "left"
end

-- One row for each scripted input, in target order for its player. A player's
-- targets never repeat.
function rows(player)
    local out = {}
    for index,phase in ipairs(PHASES) do
        if phase[1] == player then
            table.insert(out,{target=phase[2],action="take"})
            for i = 0,phase[3]-phase[2]-2 do
                table.insert(out,{target=phase[2]+1+i,action=direction(i,index)})
            end
            table.insert(out,{target=phase[3],action="release"})
        end
    end
    return out
end

function script(player,anchor)
    local lines = {}
    for _,row in ipairs(rows(player)) do
        local tick = anchor + row.target
        table.insert(lines,string.format("%.0f %.0f %s\n",tick-6,tick,row.action))
    end
    return table.concat(lines)
end

-- Both baselines must be at or before the anchor, so the settle is never shorter
-- than 15 s after the later one (Rendering's first condition).
function plan(input,stock,anchor,source_tick,scripts)
    assert(input.mode == "Steady" and stock.SchemaVersion == 1 and stock.Experience == "movement" and
           stock.TickRateHz == 60 and stock.InputLeadTicks == 6 and anchor % 1 == 0 and
           anchor - source_tick == LEAD,"original steady selection differs")
    local function baseline(role) return {Kind="FirstBaseline",SourceRole=role,ByTick=anchor} end
    local function start(role)
        return {Action="Start",Role=role,Attempt=1,Script=scripts[role..":1"].Path,
                ScriptSha256=scripts[role..":1"].Sha256}
    end
    return {SchemaVersion=1,Mode=input.mode,Subject=stock.Subject,Experience=stock.Experience,
        AnchorTick=anchor,AnchorSourceTick=source_tick,AnchorLeadTicks=LEAD,
        BeforeB="steady-a-baseline",Scripts=scripts,Expected={},ProtectedControls={},BlankSteps={},
        Signals={["host-ready"]={Kind="HostReady",SourceRole="Host"},
            ["steady-a-baseline"]=baseline("A"),["steady-b-baseline"]=baseline("B")},
        Steps={{Action="Start",Role="Host"},
            start("A"),{Action="Wait",Role="A",Signal="steady-a-baseline"},
            start("B"),{Action="Wait",Role="B",Signal="steady-b-baseline"},
            {Action="Hold",Role="Host",UntilTick=anchor+STOP},
            {Action="Stop",Role="B",Attempt=1,Mode="Clean"},
            {Action="Stop",Role="A",Attempt=1,Mode="Clean"},
            {Action="Stop",Role="Host",Mode="Clean"}}}
end

-- The first scripted row a client missed, from its stderr text, or nil. It only
-- explains a failed run and never decides one.
function script_miss(player,anchor,text)
    local target,confirmed = text:match("client input script missed target (%d+) at confirmed tick (%d+)")
    if not target then return nil end
    local offset,miss = tonumber(target) - anchor,nil
    miss = {role=player,offset=offset,targetTick=tonumber(target),confirmedTick=tonumber(confirmed)}
    for index,row in ipairs(rows(player)) do
        if row.target == offset then miss.row,miss.action = index,row.action end
    end
    return miss
end

-- A client may only be asked to stop after the whole window.
function check_window(anchor,latest_tick)
    assert(type(latest_tick) == "number" and latest_tick >= anchor + STOP,
           "steady window not finished before stop")
end

-- journal: sequence -> Host row. commits: tick -> laneCommit row. ids: per
-- player the decimal text of its admitted player and epoch. null: the decoder's
-- null. decimal: the reader's exact decimal text of a journal integer. note, if
-- given, receives the scripted row the Host missed before the refusal.
function verify(journal,commits,footer,anchor,ids,null,decimal,note)
    local function absent(v) return v == nil or v == null end
    local function same(v,id) return not absent(v) and decimal(v) == id end
    local function at(offset) return string.format("%.0f",anchor+offset) end
    assert(footer and footer.complete == true and footer.droppedRecords == 0,"steady capture incomplete")
    local collected,first,applied,stop = {},{},{},nil
    local function text(v) if not absent(v) then return decimal(v) end end
    for sequence,row in pairs(journal) do
        if row.kind == "host_input_collected" then
            -- A client resends recent Moves and the Host journals every copy. Copies
            -- must agree; arrival is judged on the earliest in journal order.
            local key = decimal(row.epoch).."/"..decimal(row.targetTick)
            local kept = collected[key]
            assert(not kept or text(row.player) == text(kept.player) and
                   text(row.inputSequence) == text(kept.inputSequence) and row.action == kept.action,
                   "steady repeated input differs")
            if not kept or sequence < first[key] then collected[key],first[key] = row,sequence end
        elseif row.kind == "appliedLaneInput" then
            local key = decimal(row.player).."/"..decimal(row.tick)
            assert(not applied[key],"steady input applied twice")
            applied[key] = row
        elseif row.kind == "hostStop" then
            assert(not stop,"second Host stop row")
            stop = row
        end
    end
    assert(stop and stop.debt == 0 and stop.appExitCode == 0,"steady Host stop differs")
    local function snapshot(offset)
        local row = assert(commits[anchor+offset],"steady commit missing at anchor+"..offset)
        return row.snapshot,row
    end
    assert(absent(snapshot(-1).owner),"lane owned before the first Take")

    local moves = {A=0,B=0}
    for _,player in ipairs({"A","B"}) do
        local id,epoch = assert(ids[player].player),assert(ids[player].epoch)
        for _,input in ipairs(rows(player)) do
            local tick = anchor + input.target
            local function held(value,message)
                if not value and note then
                    note({role=player,offset=input.target,targetTick=tick,action=input.action,refusal=message})
                end
                return assert(value,message)
            end
            local arrival = held(collected[epoch.."/"..at(input.target)],
                                 "steady input not collected at anchor+"..input.target)
            held(arrival.collectedTick <= tick,"steady input collected late")
            held(same(arrival.player,id) and arrival.action == input.action,"steady collected input differs")
            if input.action ~= "release" then
                local row = held(applied[id.."/"..at(input.target)],
                                 "steady input not applied at anchor+"..input.target)
                assert(row.action == input.action,"steady applied action differs")
                if input.action == "take" then
                    assert(absent(row.beforeOwner) and same(row.afterOwner,id) and
                           row.afterRevision == row.beforeRevision + 1,"steady Take differs")
                else
                    local delta = row.afterXMm - row.beforeXMm
                    assert(input.action == "right" and delta > 0 or input.action == "left" and delta < 0,
                           "steady Move did not move")
                    assert(not absent(row.requestId),"steady Move lacks its request")
                    moves[player] = moves[player] + 1
                end
            end
        end
    end
    assert(moves.A == 2564 and moves.B == 1923,"steady Move totals differ")

    for index,phase in ipairs(PHASES) do
        local release,following = phase[3],PHASES[index+1]
        local before,last_commit = snapshot(release-1)
        local last_move = applied[ids[phase[1]].player.."/"..at(release-1)]
        assert(same(before.owner,ids[phase[1]].player),"steady owner lost before Release")
        local expected_direction = last_move.action == "right" and 1 or -1
        assert(last_commit.committedDirection == expected_direction and
               same(last_commit.requestId,decimal(last_move.requestId)) and
               last_commit.beforeXMm == last_move.beforeXMm and last_commit.afterXMm == last_move.afterXMm,
               "steady last Move commit differs at anchor+"..(release-1))
        local after,row = snapshot(release)
        if following and following[2] == release then
            -- Same tick, B to A: the next Take proves the Release settled first.
            local next_id = ids[following[1]].player
            local take = assert(applied[next_id.."/"..at(release)],"steady handoff Take missing")
            assert(absent(take.beforeOwner) and take.beforeRevision == before.revision + 1 and
                   same(after.owner,next_id) and after.revision == before.revision + 2,
                   "steady same-tick handoff differs")
        else
            assert(absent(after.owner) and after.revision == before.revision + 1 and
                   absent(row.committedDirection),"steady Release differs")
        end
    end

    local last = PHASES[#PHASES][3]
    local _,last_move_commit = snapshot(last-1)
    local final = snapshot(last)
    for offset = last,LAST_COMMIT do
        local after,row = snapshot(offset)
        assert(absent(after.owner) and absent(row.committedDirection) and
               row.beforeXMm == last_move_commit.afterXMm and row.afterXMm == last_move_commit.afterXMm and
               after.revision == final.revision,
               "lane claimed or moving after the final Release")
    end

    -- No other ownership change: every tick names the owner its phase gives it.
    for offset = 0,last-1 do
        local owner
        for _,phase in ipairs(PHASES) do
            if offset >= phase[2] and offset < phase[3] then owner = ids[phase[1]].player end
        end
        local after = snapshot(offset)
        if owner then assert(same(after.owner,owner),"steady owner changed at anchor+"..offset)
        else assert(absent(after.owner),"lane owned between phases at anchor+"..offset) end
    end
    return {moves=moves,handoffs=#PHASES-1,finalReleaseTick=anchor+last}
end

-- Offered and outcome lines of one client. each_line calls its argument once for
-- every complete stdout line.
function check_stdout(player,each_line)
    local offers = 0
    each_line(function(line)
        if line:sub(1,13) == "client_input " then offers = offers + 1
        elseif line:sub(1,15) == "client_outcome " then
            assert(line:find(" refusal=None$"),"steady client input refused")
        end
    end)
    assert(offers == #rows(player),"steady client offered a different input count")
    return offers
end
