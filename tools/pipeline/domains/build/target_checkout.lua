local function git(e, dir, args, opt)
    local argv = {"-c", "user.email=fixture@example.invalid", "-c", "user.name=fixture",
                  "-c", "core.autocrlf=false", "-c", "commit.gpgSign=false", "-c", "core.hooksPath=" .. path.join(e.temp, "no-hooks")}
    for _, arg in ipairs(args) do table.insert(argv, arg) end
    opt = opt or {}
    opt.curdir = dir
    local text = e.invoke(e, e.git, argv, opt)
    return (text:gsub("%s+$", ""))
end

local function checkout(f, e, dir, folders)
    local main, tree = path.join(dir, "main"), path.join(dir, "main/.data/tmp/tree")
    f.put(main, ".gitignore", ".data/\n")
    f.put(main, ".cargo/config.toml", "[build]\n")
    for _, folder in ipairs(folders or {}) do f.put(main, folder .. "/build.rs", "fn main() {}\n") end
    git(e, main, {"init", "-q"})
    git(e, main, {"add", "-A"})
    git(e, main, {"commit", "-q", "-m", "control"})
    git(e, main, {"worktree", "add", "-q", "--detach", tree})
    return main, tree
end

local function engine(f, e, dir, spec)
    local main = checkout(f, e, dir, spec.folders)
    git(e, main, {"clone", "--no-hardlinks", "-q", main, path.join(dir, "clone")})
    local commit = git(e, main, {"rev-parse", "HEAD"})
    assert(#commit >= 40 and commit:match("^%x+$"))
    assert(e.envs.GIT_CEILING_DIRECTORIES == path.join(e.root, "engine"), "wrong engine Git boundary")
    for _, name in ipairs(spec.trees) do
        local tree = path.join(dir, name)
        local function digest()
            return e.files.fingerprint(e.files.snapshot(tree, {"engine"}))
        end
        local before = digest()
        f.put(tree, spec.folders[1] .. "/build.rs", "fn main() { }\n")
        local edited = digest()
        f.put(tree, "engine/new.rs", "fn added() {}\n")
        local added = digest()
        assert(before ~= edited and edited ~= added, "tree hash ignored changed sources")
        local cap = {GIT_CEILING_DIRECTORIES = path.join(tree, "engine")}
        assert(git(e, tree, {"rev-parse", "HEAD"}, {envs = cap}) == commit)
        for _, folder in ipairs(spec.folders) do
            local cwd, status = path.join(tree, folder), nil
            assert(git(e, cwd, {"rev-parse", "HEAD"}) == commit)
            f.refuse(function()
                git(e, cwd, {"rev-parse", "HEAD"}, {envs = cap, exited = function(value) status = value end})
            end, "status 128")
            assert(status == 128, "engine folder inherited a commit")
        end
        assert(digest() == added, "Git discovery changed source identity")
    end
end

function check(ctx, f, e, policy, dir, spec)
    if spec.folders then return engine(f, e, dir, spec) end
    local main, tree = checkout(f, e, dir)
    local home, action = path.join(dir, "home"), spec.action
    local opts = {rootdir = ctx.root, anonymous = true}
    local tools = import("tools.pipeline.domains.build.target_tools", opts)
    local bindings = import("tools.pipeline.domains.build.target_bindings", opts)
    local caller, control = bindings.boundary(ctx, f, dir), tools.toolchain(f, e.files, dir)
    local started = 0
    control.git, control.temp = e.git, e.temp
    control.invoke = function(current, program, args)
        if program == current.git then return e.invoke(e, e.git, args, {curdir = current.root}) end
        assert(program == current.cargo and args[1] == "tree", "unexpected fixture command")
        started = started + 1
        return "", ""
    end
    os.mkdir(home)
    local function observe()
        local found = {}
        for _, file in ipairs(policy.configs(e, tree, home, dir)) do
            table.insert(found, path.relative(file, dir):gsub("\\", "/") .. "")
        end
        f.equal(found, spec.expected)
        control.root, control.cargo_home, control.output = tree, home, path.join(tree, ".data/build")
        local before = started
        if #found == 0 then
            caller.invoke(ctx, control, {"tree"})
            assert(started == before + 1, "control did not start Cargo")
        else
            f.refuse(function() caller.invoke(ctx, control, {"tree"}) end,
                "unexpected Cargo config", "unexpected ancestor cargo config", "changed shared Cargo config", "status 128")
            assert(started == before, "Cargo started with outside settings")
        end
    end
    f.equal(policy.configs(e, tree, home, dir), {})
    if action == "above" then
        for _, folder in ipairs({".cargo", "main/.data/.cargo"}) do
            f.put(dir, folder .. "/config"); f.put(dir, folder .. "/config.toml")
        end
        f.put(main, ".cargo/config")
    elseif action == "home" then
        f.put(home, "config"); f.put(home, "config.toml")
    elseif action == "own" then f.put(tree, ".cargo/config")
    elseif action == "edited" then
        f.put(main, ".cargo/config.toml", "[build]\n[env]\n")
        observe()
        git(e, main, {"add", "-A"})
        observe()
        git(e, main, {"reset", "-q"})
        git(e, main, {"update-index", "--assume-unchanged", ".cargo/config.toml"})
    elseif action == "uncommitted" then
        git(e, main, {"rm", "-q", "--cached", ".cargo/config.toml"})
        git(e, main, {"commit", "-q", "-m", "removed"})
    elseif action == "clone" then
        tree = path.join(main, ".data/tmp/clone")
        git(e, main, {"clone", "--no-hardlinks", "-q", main, tree})
    elseif action == "refuse" then
        f.put(dir, ".cargo/config.toml", "[env]\n")
    else assert(action == "worktree", "unknown checkout case") end
    observe()
end
