-- Pure evaluation of a completed process census. No process metadata is returned.
local data = import("data", {rootdir=path.join(os.scriptdir(), "../../core"), anonymous=true})
local json = import("core.base.json",{anonymous=true})
local native = {["wreckshop-launch"]=true, cargo=true, rustc=true, xmake=true, wreckshop=true,
                ["wreckshop-worker"]=true, ["wreckshop-client-incompatible"]=true,
                ["wreckshop-private-files"]=true}
local shells = {pwsh=true, powershell=true}

local function text(value)
    return type(value) == "string" and value:find("%S") ~= nil
end

local function pid(value)
    return type(value) == "number" and value >= 1 and value <= 4294967295 and value == math.floor(value)
end

function decide(input)
    local result = {phase="process-preflight", status="blocked-before-tests", reason="inventory-error",
                    testOutcome="not-run", selected=0, executed=0, passed=0}
    if type(input) ~= "table" or input.InventoryComplete ~= true or not data.is_array(input.Rows) or
       not pid(input.CurrentProcessId) or not text(input.ProjectRoot) then return result end
    local root, conflict = input.ProjectRoot:lower():gsub("\\", "/"), false
    for i=1,#input.Rows do
        local item = input.Rows[i]
        if type(item) ~= "table" or not text(item.Name) then return result end
        local name = item.Name:lower():gsub("%.exe$", "")
        if native[name] or shells[name] then
            if not pid(item.ProcessId) then return result end
            if item.ProcessId ~= input.CurrentProcessId then
                local image, command = item.ExecutablePath, item.CommandLine
                if image == json.purenull then image = nil end
                if command == json.purenull then command = nil end
                if (image ~= nil and type(image) ~= "string") or
                   (command ~= nil and type(command) ~= "string") then return result end
                if not text(image) or not text(command) then
                    if not text(image) and not text(command) then result.reason = "missing-both"
                    elseif not text(image) then result.reason = "missing-ExecutablePath"
                    else result.reason = "missing-CommandLine" end
                    return result
                end
                local line = command:lower():gsub("\\", "/")
                local owner = line:find(root, 1, true)
                if native[name] then
                    if image:lower():gsub("\\", "/"):sub(1,#root) == root or owner then conflict = true end
                elseif owner and (line:find("tools/cargo.ps1",1,true) or line:find("tools/wreckshop.ps1",1,true)
                    or line:find("tools/xmake.ps1",1,true)) then conflict = true end
            end
        end
    end
    if conflict then result.reason = "conflict"
    else result.status = "process-check-clear"; result.reason = "none" end
    return result
end
