-- Exact public evidence fields. Never coerce a string, boolean or array to a tick.
function integer(v, low)
    return type(v) == "number" and v >= (low or 1) and v <= 9007199254740991 and v == math.floor(v)
end

-- A declaration can precede the activation recorded for the same recipient.
-- Only the timed activation can establish admission for the comparison.
function admission(rows, client, before, null)
    local declared, active
    for _,row in ipairs(rows) do
        if row.kind == "admittedPeer" and row.epoch == client.Epoch then
            assert(not active and integer(row.sequence) and row.peer == client.Peer and row.player == client.Player,
                "wrong or repeated trial admission")
            if row.tick == nil or row.tick == null then
                assert(not declared,"repeated trial admission declaration")
                declared = row
            else
                assert(integer(row.tick) and row.tick < before
                    and (not declared or declared.sequence < row.sequence),"invalid trial activation")
                active = row
            end
        end
    end
    return assert(active,"missing timed trial activation")
end

function decimal(v)
    assert(integer(v,0), "expected an exact nonnegative coordinate")
    return string.format("%.0f", v)
end

function count(t)
    local n = 0
    for _ in pairs(t) do n = n + 1 end
    return n
end

function matches(t, expected)
    if type(t) ~= "table" then return false end
    for k,value in pairs(expected) do if t[k] ~= value then return false end end
    return true
end

function equal(a,b)
    if a == b then return true end
    if type(a) ~= "table" or type(b) ~= "table" or count(a) ~= count(b) then return false end
    for k,v in pairs(a) do if not equal(v,b[k]) then return false end end
    return true
end

function clone(t, extra)
    local out = {}
    for k,v in pairs(t) do out[k] = v end
    for k,v in pairs(extra or {}) do out[k] = v end
    return out
end

function edits(obj, changes)
    for _,edit in ipairs(changes or {}) do
        local at, last = obj, nil
        for key in edit.field:gmatch("[^.]+") do
            if last then at = at[last] end
            last = tonumber(key) or key
        end
        assert(at and at[last] ~= nil and at[last] ~= edit.to, "missing or ineffective edit " .. edit.field)
        at[last] = edit.to
    end
end

function filter(rows, field, value)
    local out = {}
    for _,r in ipairs(rows) do if r[field] == value then table.insert(out,r) end end
    return out
end

function view(line,identifier)
    local id = identifier or tonumber
    local epoch,tick,body,x,y,z,owner,rev,contacts,flag =
        line:match("^client_observation local_us=%d+ epoch=(%d+) tick=(%d+) body_id=(%d+) position_mm=%[(%-?%d+), (%-?%d+), (%-?%d+)%] owner=(%S+) revision=(%d+) contacts=(%d+) baseline=(%a+)$")
    if not epoch or (flag ~= "true" and flag ~= "false") then return nil end
    local player = owner:match("^Some%((%d+)%)$")
    if not player and owner ~= "None" then return nil end
    return {epoch=id(epoch), tick=tonumber(tick), bodyId=id(body),
        positionMm={tonumber(x),tonumber(y),tonumber(z)}, owner=player and id(player) or "None",
        revision=tonumber(rev), contacts=tonumber(contacts), baseline=flag == "true"}
end

function snapshot(epoch,tick,owner,x,revision,contacts,flag)
    return string.format("client_observation local_us=1 epoch=%d tick=%d body_id=7 position_mm=[%d, 0, 0] owner=%s revision=%d contacts=%d baseline=%s",
        epoch,tick,x,owner == "None" and "None" or "Some(" .. decimal(owner) .. ")",revision,contacts,flag)
end

function policy(leg)
    if leg == "zero" then
        return {mode="GameplayZero",cue=16,positions={-90,-80,-70,-60,-50},
            intake={{0,0,0},{1,0,1},{2,0,2},{3,0,3},{4,0,4}},survive={0,1,2,3,4}}
    end
    assert(leg == "impaired", "unrecognized trial leg")
    return {mode="GameplayImpaired",cue=17,positions={-90,-80,-80,-70,-60},
        intake={{1,0,5},{3,0,5},{1,1,6},{0,0,7},{0,1,8},{4,0,13}},survive={0,1,3,4}}
end
