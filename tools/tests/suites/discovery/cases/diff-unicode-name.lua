-- Rebuild the digest from Git's own bytes, without the reader under test.
local function expected(ctx, build, files, dir, settings, work_dir, names)
    local function git(...)
        local args = {"--no-optional-locks", "-C", dir, ...}
        local out = path.join(work_dir, "git.raw")
        build.guarded(ctx.host, function()
            os.execv("git", args,
                {setenvs = {GIT_CONFIG_NOSYSTEM = "1", GIT_CONFIG_GLOBAL = settings}, stdout = out})
        end)
        return io.readfile(out, {encoding = "binary"})
    end
    assert(git("ls-files", "-z", "--others", "--exclude-standard") == table.concat(names, "\0") .. "\0",
           "unexpected untracked listing")
    -- Nothing is staged, so the second part is empty.
    local tree = git("diff", "HEAD", "--binary", "--no-ext-diff")
    local parts = {tree, ""}
    for _, name in ipairs(names) do
        table.insert(parts, name .. "\0" .. files.file_hash(path.join(dir, name)))
    end
    return files.digest(table.concat(parts, "\0")), tree
end

function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local f = import("domains.verification.discovery.fixture", {rootdir = base, anonymous = true})
    local files = import("domains.build.files", {rootdir = base, anonymous = true})
    local build = import("domains.build.process", {rootdir = base, anonymous = true})
    local evidence = import("domains.verification.discovery.evidence", {rootdir = base, anonymous = true})
    -- A caller may already hold these, as a validation slot does. Evidence must replace them, not extend them.
    local names, prior = {"GIT_CONFIG_NOSYSTEM", "GIT_CONFIG_GLOBAL"}, {}
    for _, name in ipairs(names) do prior[name] = os.getenv(name) end
    os.setenv(names[1], "1")
    os.setenv(names[2], path.join(work_dir, "inherited-gitconfig"))
    local problem
    try {
        function()
            local dir, settings = evidence.init(work_dir)
            local clean = evidence.diff(dir, settings)
            local name = path.join(dir, "café.txt")
            f.write(name, "one")
            local first = evidence.diff(dir, settings)
            f.write(name, "two")
            local second = evidence.diff(dir, settings)
            assert(clean ~= first and first ~= second, "untracked Unicode path was ignored")
            -- Two NUL bytes near the start of the listing are enough for Xmake to take it for UTF-16.
            local listed = {"café.txt", "one.txt", "two.txt"}
            f.write(path.join(dir, listed[2]), "one")
            f.write(path.join(dir, listed[3]), "two")
            local several = expected(ctx, build, files, dir, settings, work_dir, listed)
            assert(evidence.diff(dir, settings) == several, "several untracked names were misread")
            -- A text read would also turn this CRLF into LF.
            f.write(path.join(dir, "control.txt"), "changed\r\n")
            local patched, tree = expected(ctx, build, files, dir, settings, work_dir, listed)
            assert(tree:find("+changed\r\n", 1, true), "the fixture patch holds no CRLF")
            assert(evidence.diff(dir, settings) == patched, "the patch bytes were changed")
        end,
        catch {function(errors) problem = tostring(errors) end}
    }
    for _, name in ipairs(names) do os.setenv(name, prior[name] or "") end
    assert(not problem, problem)
    return true
end
