-- Host bindings. Target roles are never executed by a cross host.
function startup()
    return {lifetime=true, normal=2, extra=4, leftover=4, grandchild=6, names={"conhost","wreckshop-launch"}}
end

function graphical_session()
    return true
end

-- MAIN supplies its one completed inventory on a private, closed-at-EOF pipe.
-- Read before session preparation. Never put the payload or decoder errors on ctx.
function process_preflight(root)
    local source = os.getenv("WRECKSHOP_PROCESS_PREFLIGHT")
    if source == nil then return end
    local pcall = import("lib.lua.pcall", {anonymous=true})
    local function decision(reason)
        return {phase="process-preflight", reason=reason, testOutcome="not-run",
                status=reason == "none" and "process-check-clear" or "blocked-before-tests",
                selected=0, executed=0, passed=0}
    end
    -- Only constant stages may escape the protected call, never exception text.
    local stage = "stdin-mode"
    local ok, result = pcall(function()
        if source ~= "stdin" or io.stdin:isatty() then return end
        stage = "imports"
        local opts = {rootdir=root, anonymous=true}
        local data = import("tools.pipeline.core.data", opts)
        local adapter = import("tools.workflow.process-preflight", opts)
        stage = "stdin-read"
        local raw = io.read("*a")
        if type(raw) ~= "string" or #raw == 0 then return end
        stage = "encoding"
        if raw:sub(1,3) == "\239\187\191" or not utf8.len(raw) then return end
        stage = "json"
        local input = data.decode(raw, "process inventory")
        stage = "envelope"
        if not data.is_object(input) or input.InventoryComplete ~= true or
           not data.is_array(input.Rows) then return end
        stage = "project-root"
        if type(input.ProjectRoot) ~= "string" or
           input.ProjectRoot:lower():gsub("\\","/") ~= root:lower():gsub("\\","/") then return end
        -- CurrentProcessId belongs to the census owner, before Xmake was started.
        stage = "row-count"
        if input.ProcessCount ~= #input.Rows then return end
        local owners = 0
        for _,item in ipairs(input.Rows) do
            stage = "row-shape"
            if not data.is_object(item) or type(item.Name) ~= "string" or not item.Name:find("%S") then return end
            if item.ProcessId == input.CurrentProcessId then owners = owners + 1 end
        end
        stage = "operator"
        if type(input.CurrentProcessId) ~= "number" or owners ~= 1 then return end
        stage = "adapter"
        local response = table.pack(adapter.run({root=root, inputs=input}))
        stage = "decision"
        local row = response[1]
        local reasons = {none=true, conflict=true, ["inventory-error"]=true, ["missing-both"]=true,
                         ["missing-ExecutablePath"]=true, ["missing-CommandLine"]=true}
        if response.n ~= 1 or not data.is_object(row) or not reasons[row.reason] then return end
        local expected = decision(row.reason)
        for key,value in pairs(expected) do if row[key] ~= value then return end end
        for key in pairs(row) do if expected[key] == nil then return end end
        if row.reason == "inventory-error" then stage = "inventory" end
        return expected
    end)
    if ok and result and result.reason ~= "inventory-error" then return result end
    print("Process preflight inventory-error [%s]", stage)
    return decision("inventory-error")
end

function fixture_inputs()
    return {external_linker=false, apple_sdk=false}
end

function canonical(value)
    return value:lower()
end

function trial_rust()
    return true
end

function configure(ctx, e)
    e.role_root = path.join(e.output, "live")
    e.envs.TEMP, e.envs.TMP = e.temp, e.temp
    e.envs.CARGO_TARGET_X86_64_PC_WINDOWS_GNULLVM_LINKER = e.linker
end
