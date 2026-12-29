-- Caller-facing Cargo checks. Keep the workspace and tool-home search independent.
local function canonical(file)
    return (path.absolute(file):gsub("\\", "/"))
end

local function committed(e, folder, filename)
    local function read(argv)
        local text = e.invoke(e, e.git, argv, {curdir = folder})
        return text:gsub("\r\n", "\n")
    end
    if read({"ls-tree", "HEAD", "--", ".cargo/config.toml"}) == "" then return false end
    return read({"show", "HEAD:.cargo/config.toml"}) == io.readfile(filename):gsub("\r\n", "\n")
end

function configs(e, root, home, boundary)
    local common = e.invoke(e, e.git, {"rev-parse", "--path-format=absolute", "--git-common-dir"}, {curdir = root})
    local primary = path.directory(common:match("^[^\r\n]+"))
    local shared = canonical(path.join(primary, ".cargo/config.toml"))
    local own = canonical(path.join(root, ".cargo/config.toml"))
    local findings = {}
    local function inspect(folder)
        for _, name in ipairs({"config", "config.toml"}) do
            local file = path.join(folder, name)
            if os.exists(file) or os.islink(file) then
                local key = canonical(file)
                local valid = not os.islink(folder) and not os.islink(file) and os.isfile(file)
                local allowed = valid and (key == own or (key == shared and committed(e, primary, file)))
                if not allowed then table.insert(findings, key) end
            end
        end
    end
    inspect(home)
    local current = root
    while current and path.is_absolute(current) do
        inspect(path.join(current, ".cargo"))
        if boundary and canonical(current) == canonical(boundary) then break end
        local parent = path.directory(current)
        if parent == current then break end
        current = parent
    end
    return findings
end

