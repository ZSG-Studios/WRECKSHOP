-- WS-235: a launch failure outside role supervision publishes a fixed code.
-- The real launch run route, publisher and reason table decide. Only the platform
-- resolver and the public provider are stubs under a fixture root.
local secret = "PRIVATE-SECRET-7f3a"

local copied = {
    "tools/pipeline/core/launch.lua",
    "tools/pipeline/core/command_options.lua",
    "tools/pipeline/core/data.lua",
    "tools/pipeline/domains/launch/status.lua",
    "tools/pipeline/domains/launch/reason.lua",
    "tools/pipeline/domains/launch/outcome.lua"
}

local stubs = {
    ["tools/pipeline/core/platform.lua"] = [[
function resolve()
    return {can_execute=true,host_arch="x86_64",target_arch="x86_64"}
end
]],
    ["tools/pipeline/domains/launch/public.lua"] = [[
function run(ctx)
    if ctx.fixture_code then ctx.launch_record.failureCode = ctx.fixture_code end
    if ctx.fixture_failure then raise("%s",ctx.fixture_failure) end
end
]]
}

local function private_free(value)
    if type(value) == "string" then
        assert(not value:find(secret,1,true) and not value:find("server.bin",1,true),
               "published text kept private text")
    elseif type(value) == "table" then
        for key,item in pairs(value) do private_free(key); private_free(item) end
    end
end

function check(ctx,work)
    -- The launch route itself refuses an isolated slot or fixture environment.
    assert(not os.getenv("WRECKSHOP_VALIDATION_SLOT") and not os.getenv("WRECKSHOP_FIXTURE_RUN")
           and not os.getenv("WRECKSHOP_FIXTURE_TASK"), "This control needs the primary workspace")
    local data = import("tools.pipeline.core.data",{rootdir=ctx.root,anonymous=true})
    local pcall = import("lib.lua.pcall",{anonymous=true})
    local root = path.join(work,"r")
    assert(not os.exists(root) and not os.islink(root),"Expected a fresh launch fixture")
    for _,name in ipairs(copied) do
        os.mkdir(path.directory(path.join(root,name)))
        os.cp(path.join(ctx.root,name),path.join(root,name))
    end
    for name,text in pairs(stubs) do
        os.mkdir(path.directory(path.join(root,name)))
        io.writefile(path.join(root,name),text)
    end
    local launch = import("tools.pipeline.core.launch",{rootdir=root,anonymous=true})
    local place = path.join(root,"private","server.bin")
    local during = "role-graph failed during before-launch"
    local samples = {
        {failure="Changed role image: token=" .. secret .. " at " .. place .. "; cleanup failure",
         code="changed-role-image",primary=during},
        {failure=secret .. " at " .. place,code="unclassified",primary=during},
        {failure="Changed role image",earlier="session-deadline-expired",
         code="session-deadline-expired",primary=during},
        -- A provider that returns nothing is refused by the route itself.
        {code="missing-or-invalid-result-for",primary="Missing or invalid result for role-graph"}
    }
    for index,sample in ipairs(samples) do
        local current = {root=root,command="role-graph",host="windows",target="windows",offline=false,
            fixture_failure=sample.failure,fixture_code=sample.earlier,cancelled=function() return false end}
        local ok,why = pcall(launch.run,current)
        assert(not ok and tostring(why):find(sample.primary,1,true),
               "sample " .. index .. " was accepted or lost its reason: " .. tostring(why))
        local record = data.read(path.join(current.work_dir,"launcher.json"))
        local receipt = data.read(path.join(current.work_dir,"result.json"))
        assert(record.failureCode == sample.code,
               "sample " .. index .. " code " .. tostring(record.failureCode) .. ", expected " .. sample.code)
        assert(record.result == "fail" and receipt.result == "fail" and receipt.exitCode == 1
               and receipt.error == sample.primary and receipt.failureCode == nil,
               "sample " .. index .. " receipt differs")
        private_free(record)
        private_free(receipt)
        private_free(tostring(why))
    end
    return true
end
