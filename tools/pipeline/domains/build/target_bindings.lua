-- Import a private copy when a test needs to supply the process environment or
-- bound the checkout ancestry. Never set the master process's variables or cwd.
local function field(name, value)
    return string.format("[%q]=%q", name, value)
end

function environment(ctx, f, dir, variables)
    local root = path.join(dir, "fixture-" .. hash.uuid4())
    local values = {}
    for name, value in pairs(variables) do table.insert(values, field(name, value)) end
    local prelude = "local fixture = {" .. table.concat(values, ",") .. "}\n" ..
        "local function inherited(name) if fixture[name] ~= nil then return fixture[name] end return os.getenv(name) end\n"
    local function copy(name, inject)
        local source = io.readfile(path.join(ctx.root, name))
        if inject then source = prelude .. source:gsub("os%.getenv%s*%(", "inherited(") end
        f.put(root, name, source)
    end
    for _, name in ipairs({"core/platform.lua", "core/data.lua", "domains/build/files.lua", "domains/build/process.lua",
                           "domains/build/unix.lua"}) do copy("tools/pipeline/" .. name) end
    copy("tools/pipeline/domains/build/environment.lua", true)
    local backend = "tools/pipeline/backends/" .. ctx.host .. "/"
    for _, file in ipairs(os.files(path.join(ctx.root, backend, "*.json"))) do copy(backend .. path.filename(file)) end
    copy(backend .. "platform.lua")
    copy(backend .. "build.lua", true)
    local domain = import("tools.pipeline.domains.build.environment", {rootdir = root, anonymous = true, nocache = true})
    return domain.resolve({root = root, host = ctx.host, target = ctx.target, host_arch = ctx.host_arch,
                           target_arch = ctx.target_arch, inputs = {}, command = "doctor", offline = true})
end

function boundary(ctx, f, dir)
    -- The case is itself under the master's .data. Stop parent traversal at
    -- this virtual volume root so the real checkout is not a planted config.
    local source = io.readfile(path.join(ctx.root, "tools/pipeline/domains/build/cargo.lua"))
    local prelude = string.format([[
local outer = path
local path = {}
for k, v in pairs(outer) do path[k] = v end
path.directory = function(file)
    if file == %q then return file end
    return outer.directory(file)
end
]], dir)
    f.put(dir, "cargo_fixture.lua", prelude .. source)
    return import("cargo_fixture", {rootdir = dir, anonymous = true, nocache = true})
end

function managed(ctx, f, spec, dir)
    local source = io.readfile(path.join(ctx.root, "tools/pipeline/domains/backlog/managed.lua"))
    -- Exercise the same private helper used by the shared invocation wrapper.
    f.put(dir, "managed_fixture.lua", source .. "\nfunction fixture(dir) check_sdk(dir) end\n")
    local module = import("managed_fixture", {rootdir = dir, anonymous = true, nocache = true})
    local project = f.put(dir, "checkout/addon/shared/src/Guest.csproj")
    local stage = path.join(dir, "checkout/stage")
    os.mkdir(stage)
    module.fixture(stage)
    module.fixture(path.directory(project))
    local config = f.put(dir, spec.outside, "{}")
    f.refuse(function() module.fixture(stage) end, config)
    f.refuse(function() module.fixture(path.directory(project)) end, config)
    local wrapper = assert(source:match("local function run%(name, args, label%)(.-)common%.checked%("), "missing managed command guard")
    for _, argument in ipairs(spec.flags) do
        assert(wrapper:find('"' .. argument .. '"', 1, true), "missing managed flag " .. argument)
    end
    for _, fragment in ipairs({'args[1] == "build"', 'args[1] == "msbuild"', "check_sdk(work)",
                               "check_sdk(path.directory(args[2]))", '"no-user-extensions"'}) do
        assert(wrapper:find(fragment, 1, true), "missing managed guard " .. fragment)
    end
    for _, operation in ipairs({"build", "msbuild"}) do
        assert(source:match('run%("dotnet",%s*{%s*"' .. operation .. '"'), "missing managed invocation " .. operation)
    end
end
