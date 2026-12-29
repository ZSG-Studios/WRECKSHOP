local retired = {
    game = {"host", "src", "worker", "wasm", "addons", "experiences"},
    wasm = {"addons"},
    libraries = {"wasmtime"}
}

-- The original import predates the engine directory. Only the exact Git log
-- fallback following the current-directory lookup may name its old trailer.
local original = "libraries" .. "/wasmtime"
local trailer = "$record = Invoke-SourceGit log -1 '--grep=^git-subtree-dir: " .. original .. "/*$' '--format=%b' HEAD"
local compatibility_assertion = "$_.Line.Trim() -cne '" .. trailer:gsub("'", "''") .. "'"
local lookups = {
    ["pipeline/domains/build/upstream.lua"] = {
        "local function history(folder)",
        'return git("log","-1","--grep=^git-subtree-dir: " .. folder .. "/*$","--format=%b","HEAD")',
        "end",
        "local body = history(dir)"
    },
    ["pipeline/domains/build/lifecycle-native/src/notices.rs"] = {
        "let history = |name:&str| -> Result<String> {",
        'let output = Command::new(git).current_dir(root).args(["log","-1",&format!("--grep=^git-subtree-dir: {name}/*$"),"--format=%b","HEAD"]).output()?;',
        'require(output.status.success(),"could not read pinned subtree history")?;',
        "Ok(String::from_utf8(output.stdout)?)",
        "};",
        "let mut record = history(project)?;"
    }
}

local function stale(relative, text)
    for raw in text:gmatch("[^\r\n]+") do
        local trimmed = raw:match("^%s*(.-)%s*$")
        local history = relative == "upstream.ps1" and trimmed == trailer
        local assertion = relative == "tests/suites/layout/cases/retired-tool-paths.ps1"
                          and trimmed == compatibility_assertion
        if not history and not assertion then
            local line = raw:lower():gsub("\\", "/")
            for parent, names in pairs(retired) do
                if line:find(parent .. "/", 1, true) then
                    for _, name in ipairs(names) do
                        if line:find("%f[%w_]" .. parent .. "/" .. name .. "%f[^%w_%-]") then return raw end
                    end
                end
            end
        end
    end
end

local function controls()
    assert(not stale("upstream.ps1", trailer) and stale("another.ps1", trailer))
    assert(stale("upstream.ps1", trailer .. " " .. original))
    for file, lookup in pairs(lookups) do
        local source = table.concat(lookup, "\n")
        assert(not stale(file, source), "Rejected current Git history lookup")
        assert(stale(file, source .. "\n" .. original .. "/src"), "Accepted a retired live directory")
        assert(stale(file, source .. "\n" .. trailer), "Accepted a legacy fallback in a portable reader")
    end
end

-- The current build readers obtain the historical name from provenance data.
-- Require the checked identity and the two Git-only uses even when no literal
-- retired path is left in either reader.
local function provenance(ctx)
    local base = "tools/pipeline/domains/build/"
    local document = ctx.data.read(path.join(ctx.root, base .. "provenance.json"))
    local prior = document.wasmtime.previousSubtree
    assert(document.schema == 1 and document.wasmtime.current == "engine/wasmtime" and
           ctx.data.is_array(prior) and #prior == 2 and table.concat(prior, "/") == original,
           "The Wasmtime subtree history identity changed")
    local uses = {
        ["upstream.lua"] = {
            'if body == "" and name == "wasmtime" then', 'local names = provenance.wasmtime.previousSubtree',
            'provenance.wasmtime.current == dir', 'names[1] == "libraries" and names[2] == name',
            'body = history(table.concat(names,"/"))'
        },
        ["lifecycle-native/src/notices.rs"] = {
            'if record.trim().is_empty() && project == "engine/wasmtime" {',
            'let previous = &history_map["wasmtime"]["previousSubtree"]',
            'history_map["wasmtime"]["current"]==project', 'previous==&json!(["libraries","wasmtime"])',
            'record = history(&format!("{}/{}",previous[0].as_str().unwrap(),previous[1].as_str().unwrap()))?'
        }
    }
    for name, tokens in pairs(uses) do
        local source = ctx.layout.source(ctx, base .. name)
        local lookup = lookups["pipeline/domains/build/" .. name]
        local offset = 1
        for i = 1, #lookup do
            local _, last = source:find(lookup[i], offset, true)
            offset = assert(last, "Missing Git history reader in " .. name) + 1
        end
        for _, token in ipairs(tokens) do
            local _, last = source:find(token, offset, true)
            offset = assert(last, "Missing guarded history lookup in " .. name) + 1
        end
    end
end

function check(ctx, row, work_dir)
    controls()
    provenance(ctx)
    local tools = path.join(ctx.root, "tools")
    for _, extension in ipairs({"ps1", "psd1", "proj", "mjs", "rs", "lua", "json"}) do
        for _, file in ipairs(os.files(path.join(tools, "**." .. extension))) do
            if ctx.cancelled() then raise("Layout scan cancelled") end
            local relative = ctx.layout.relative(file, tools)
            local raw = stale(relative, io.readfile(file))
            if raw then raise("Stale tooling path in %s: %s", relative, raw) end
        end
    end
    return true
end
