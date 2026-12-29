

function linker(ctx, common, env)
    return common.checked(ctx, env.linker, {"-flavor", "gnu", "--version"}, "world-linker")
end

function flags()
    return {"-C", "link-self-contained=yes", "-C", "link-arg=-Xlink=-lldignoreenv"}
end

function variables()
    return {"SystemRoot", "WINDIR", "TEMP", "TMP"}
end

function display() return "window" end
function kill_on_close() return true end

local denied = {["vulkan-1.dll"] = true, ["d3d11.dll"] = true, ["d3d12.dll"] = true,
    ["dxgi.dll"] = true, ["opengl32.dll"] = true, ["duckdb.dll"] = true, ["steam_api64.dll"] = true}

local function canonical(file)
    local normalized = file:gsub("\\", "/"):gsub("^//%?/", "")
    assert(path.is_absolute(normalized), "relative module " .. file)
    return path.absolute(normalized):gsub("\\", "/"):lower()
end

function image(file, probe)
    local value = canonical(file)
    local root = canonical(assert(os.getenv("SystemRoot"))) .. "/"
    assert(not denied[path.filename(value)], "forbidden module " .. file)
    if value == canonical(probe) then return "probe" end
    if value:sub(1, #root) == root then return "system" end
end
