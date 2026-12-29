-- Distinguish verified payloads from commands that return only an explicit verdict.
local function text(value)
    return type(value) == "string" and value:match("%S") ~= nil
end

local function sha(value)
    return text(value) and #value == 64 and value:match("^%x+$") ~= nil
end

local function fields(value, keys)
    if type(value) ~= "table" then return false end
    for _, key in ipairs(keys) do
        if not text(value[key]) or not path.is_absolute(value[key]) then return false end
    end
    return true
end

local function strings(data, rows, nonempty)
    if not data.is_array(rows) or (nonempty and #rows == 0) then return false end
    for _, row in ipairs(rows) do if not text(row) then return false end end
    return true
end

local function snapshot(data, row)
    if not text(row.Commit) or #row.Commit ~= 40 or not row.Commit:match("^[0-9a-f]+$") or
        not sha(row.SourceSha256) or not data.is_array(row.SourceInputs) then return false end
    for _, entry in ipairs(row.SourceInputs) do
        if not data.is_object(entry) or not text(entry.Path) or not text(entry.Status) or
            type(entry.Length) ~= "number" or entry.Length < 0 or entry.Length % 1 ~= 0 or not sha(entry.Sha256) then return false end
    end
    return true
end

function accepted(command, value, data, ctx)
    if value == true then
        return command ~= "live-stage" and command ~= "live-project-identity" and command ~= "live-pin-snapshot"
            and command ~= "role-graph" and command ~= "live-pin-capture"
    end
    if not data.is_object(value) or value.failure or value.error or value.success == false or
        (value.result ~= nil and value.result ~= "pass") or (value.exitCode ~= nil and value.exitCode ~= 0) then
        return false
    end
    if command == "live-stage" then
        return fields(value,{"StageDirectory","BlankRoot","MovementRoot","Client","Server","Worker","Manifest"})
            and value.Manifest == path.join(value.StageDirectory,"stage.json")
            and value.BlankRoot == path.join(value.StageDirectory,"blank")
            and value.MovementRoot == path.join(value.StageDirectory,"movement")
    elseif command == "live-pin-snapshot" then
        return snapshot(data,value)
    elseif command == "live-project-identity" then
        if value.TickHz ~= 60 or not sha(value.ProtocolSha256) then return false end
        local record = ctx and ctx.launch_record or {}
        if value.Schema == 1 then
            return record.trialMode == nil and not record.trialMismatch and value.TrialProfile == nil and value.TrialMismatchSha256 == nil
        end
        if not record.trialMode or (value.Schema ~= 3 and value.Schema ~= 4) then return false end
        local opts = {rootdir=ctx.root,anonymous=true}
        local profile = import("tools.pipeline.domains.launch.trial_profile",opts)
        local pins = import("tools.pipeline.domains.launch.pins",opts)
        return profile.matches(ctx.root,value.TrialProfile,record.trialMode,data,pins)
            and ((value.Schema == 3 and not record.trialMismatch and value.TrialMismatchSha256 == nil)
                or (value.Schema == 4 and sha(value.TrialMismatchSha256) and sha(record.trialMismatch)
                    and value.TrialMismatchSha256 == record.trialMismatch:upper()))
    elseif command == "live-pin-capture" then
        return fields(value,{"PinsFile"}) and sha(value.Sha256) and os.isfile(value.PinsFile) and not os.islink(value.PinsFile)
            and hash.sha256(value.PinsFile):upper() == value.Sha256:upper()
    elseif command == "role-graph" then
        return text(value.target) and fields(value.expectedImages,{"client","server"})
            and strings(data,value.server,true) and strings(data,value.client,true)
            and strings(data,value.clientControl,true) and strings(data,value.typeOnly,false)
    end
    return value.result == "pass" and value.exitCode == 0
end
