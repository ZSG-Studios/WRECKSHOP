-- WS-235: a failing session provider keeps its first cause as a fixed code.
-- The product session entry and reason table decide. Its collaborators are
-- inert modules under a fixture root, so no process or device is touched.
local secret = "PRIVATE-SECRET-7f3a"

local modules = {
    ["tools/pipeline/backends/fixture/launch.lua"] = [[
function graphical_session() return true end
]],
    ["tools/pipeline/domains/launch/public.lua"] = [[
function compact_pin() return nil end
function bind_compact() end
function snapshot()
    return {Commit=string.rep("a",40),SourceSha256=string.rep("A",64),SourceInputs={}}
end
]],
    ["tools/pipeline/domains/launch/process.lua"] = [[
function environment() return {} end
function prepare() end
]],
    ["tools/pipeline/domains/launch/pins.lua"] = [[
function verify_session_source() end
]],
    ["tools/pipeline/domains/launch/live_roles.lua"] = [[
function supervise() raise("a role was supervised without a provider") end
]],
    ["tools/pipeline/domains/daybreak/launch.lua"] = [[
function prepare(ctx)
    ctx.fixture_prepared = true
    if ctx.fixture_failure then raise("%s",ctx.fixture_failure) end
end
]]
}

local function fixture(ctx,root)
    assert(not os.exists(root) and not os.islink(root),"Expected a fresh provider fixture")
    for name,text in pairs(modules) do
        local file = path.join(root,name)
        os.mkdir(path.directory(file))
        io.writefile(file,text)
    end
    os.mkdir(path.join(root,"tools/pipeline/core"))
    os.cp(path.join(ctx.root,"tools/pipeline/core/data.lua"),path.join(root,"tools/pipeline/core/data.lua"))
    local planner = path.join(root,"tools/pipeline/domains/gameplay/plan/materialize.lua")
    os.mkdir(path.directory(planner))
    io.writefile(planner,"-- fixture planner\n")
    io.writefile(path.join(root,"scenario.json"),"{}\n")
    io.writefile(path.join(root,"hook.lua"),"-- fixture hook\n")
    local function digest(file) return hash.sha256(file):upper() end
    local other = string.rep("A",64)
    io.writefile(path.join(root,"pins.json"),string.format(
        '{"Commit":"%s","SourceInputs":[],"ScenarioSha256":"%s","PlannerSha256":"%s","HookSha256":"%s",' ..
        '"ProtocolSha256":"%s","SourceSha256":"%s","StageManifestSha256":"%s","PrivateHelperSha256":"%s",' ..
        '"RoleBuildSha256":{"client":"%s","server":"%s"}}',
        string.rep("a",40),digest(path.join(root,"scenario.json")),digest(planner),
        digest(path.join(root,"hook.lua")),other,other,other,other,other,other))
end

function check(ctx,work)
    local session = import("tools.pipeline.domains.launch.session",{rootdir=ctx.root,anonymous=true})
    local json = import("core.base.json",{anonymous=true})
    local pcall = import("lib.lua.pcall",{anonymous=true})
    local root = path.join(work,"root")
    fixture(ctx,root)
    local place = path.join(root,"private","server.bin")
    local samples = {
        -- The later cleanup message must not replace the first cause.
        {"original staged artifact differs: token=" .. secret .. " at " .. place .. "; cleanup failure",
         "original-staged-artifact-differs"},
        {secret .. " at " .. place,"unclassified"},
        -- A provider that returns nothing fails the same way.
        {nil,"unclassified"}
    }
    for index=1,3 do
        local failure,expected = samples[index][1],samples[index][2]
        local record = {phase="fixture",processes={}}
        local current = {root=root,command="live-session",offline=false,host="fixture",launch_record=record,
            fixture_failure=failure,cancelled=function() return false end}
        local ok,why = pcall(session.run,current,{mode="EarlyMovement",["pins-file"]="pins.json",
            ["connection-hooks"]="hook.lua"},"scenario.json")
        assert(current.fixture_prepared,"provider was not reached: " .. tostring(why))
        assert(not ok and tostring(why):find("Approved session preparation failed",1,true),
               "provider failure was accepted or replaced")
        assert(record.failureCode == expected,
               "provider failure code " .. tostring(record.failureCode) .. ", expected " .. expected)
        assert(record.phase == "approved-session-preparation" and record.reviewedSessionInputs,
               "provider failure lost its phase or reviewed inputs")
        local published = json.encode(record) .. tostring(why)
        for _,private in ipairs({secret,"server.bin",path.filename(work) .. "/root",
                                 path.filename(work) .. "\\root"}) do
            assert(not published:find(private,1,true),"record or reason kept private text")
        end
    end
    return true
end
