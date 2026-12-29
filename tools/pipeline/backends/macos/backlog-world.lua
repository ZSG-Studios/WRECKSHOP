

function linker(ctx, common, env)
    local digest = common.sha256(env.linker)
    assert(digest == env.linker_hash, "system linker changed")
    return env.linker .. " SHA256 " .. digest
end

function option(key, value)
    return key == "SDKROOT" and type(value) == "string" and path.is_absolute(value) and os.isdir(value)
end

function flags() return {} end
function variables() return {"HOME", "TMPDIR", "LANG"} end

function display() return "window" end
function kill_on_close() return false end

function image(file, probe)
    assert(path.is_absolute(file), "relative module " .. file)
    if path.absolute(file) == path.absolute(probe) then return "probe" end
    local name = path.filename(file):lower()
    for _, library in ipairs({"vulkan", "moltenvk", "opengl", "duckdb", "steam_api", "steam_api64"}) do
        assert(name ~= library and not name:find("lib" .. library, 1, true), "forbidden module " .. file)
    end
    if file:match("^/usr/lib/") or file:match("^/System/Library/") then return "system" end
end
