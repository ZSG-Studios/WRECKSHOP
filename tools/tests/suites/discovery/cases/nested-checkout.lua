function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local f = import("domains.verification.discovery.fixture", {rootdir = base, anonymous = true})
    local abi = import("domains.verification.discovery.abi", {rootdir = base, anonymous = true})
    local box = import("domains.verification.discovery.sandbox", {rootdir = base, anonymous = true})
    local data = import("core.data", {rootdir=base, anonymous=true})
    local outer = box.checkout(ctx, work_dir)
    local inner = box.checkout(ctx, outer)
    local function prepare(dir, tag)
        local file = path.join(dir, "tools/pipeline/domains/build/catalog.json")
        f.replace(file, '"Name": "C#"', '"Name": "' .. tag .. '"')
        local env = box.environment(ctx, dir)
        local function git(argv)
            local output = env.invoke(env, env.git, argv)
            return output:trim()
        end
        git({"init", "--quiet", "--initial-branch=main"})
        git({"add", "tools/pipeline/domains/build/catalog.json", "xmake.lua"})
        git({"-c", "user.name=control", "-c", "user.email=control@example.invalid", "commit", "-q", "-m", tag})
        return git({"rev-parse", "HEAD"})
    end
    local other = prepare(outer, "OUTER")
    local commit = prepare(inner, "INNER")
    assert(other ~= commit, "nested checkouts use the same commit")
    local status, log = box.command(ctx, inner, {"list"}, outer)
    assert(status == 0 and log:find("INNER", 1, true) and not log:find("OUTER", 1, true), log)
    -- Keep the real ws command, selector and receipt. Only the guest payload is replaced.
    local coordinator = path.join(inner, "tools/tests/suites/native-guests/run.lua")
    f.write(coordinator, [[function run(ctx)
        local opts = {rootdir=ctx.root, anonymous=true}
        -- The fixture inherits the parent's reviewed tool PATH. Resolve
        -- membership from this project without allocating a build environment.
        local function git(key)
            return os.iorunv("git", {"--no-optional-locks", "-C", ctx.root, "rev-parse", key})
        end
        local top = git("--show-toplevel")
        assert(path.absolute(top:trim()) == path.absolute(ctx.root), "cannot borrow a parent commit")
        local head = git("HEAD")
        local data = import("tools.pipeline.core.data", opts)
        data.write(path.join(ctx.work_dir, "source.json"), {commit=head:trim(), root=ctx.root})
        return import("tools.pipeline.core.runner", opts).run_cases(ctx, function(row, file)
            return data.read(file).id == row.id
        end)
    end
    ]])
    local route = {"test-case", "native-guests/rust-shared-abi-v2"}
    status, log = box.command(ctx, inner, route, outer)
    assert(status == 0, log)
    local receipts = os.files(path.join(inner, ".data/validation/verification/*/result.json"))
    assert(#receipts == 1 and not os.exists(path.join(outer, ".data/validation")), "receipt written to wrong checkout")
    local result = data.read(receipts[1])
    local source = data.read(path.join(path.directory(receipts[1]), result.selections[1].work, "source.json"))
    assert(result.result == "pass" and source.root == inner and source.commit == commit, "wrong receipt source")
    local commands = import("core.commands", {rootdir=base, anonymous=true})
    abi.refuses(function() commands.route({root=inner, command="list"}, {project=outer}) end, "Unexpected --project for list")
    os.mv(path.join(inner, ".git"), path.join(inner, "no-git"))
    status, log = box.command(ctx, inner, route, outer)
    assert(status ~= 0 and log:find("cannot borrow a parent commit", 1, true), log)
    os.mv(path.join(inner, "xmake.lua"), path.join(inner, "no-xmake.lua"))
    status, log = box.command(ctx, inner, {"list"}, outer)
    assert(status ~= 0 and not log:find("OUTER", 1, true), "used parent project: " .. log)
    return true
end
