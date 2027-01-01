function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local f = import("domains.verification.discovery.fixture", {rootdir = base, anonymous = true})
    local evidence = import("domains.verification.discovery.evidence", {rootdir = base, anonymous = true})
    local dir, settings = evidence.init(work_dir)
    evidence.diff(dir, settings)
    os.mv(path.join(dir, ".git"), path.join(dir, "original.git"))
    f.write(path.join(dir, ".git"), "gitdir: nowhere")
    -- The first command evidence.diff runs, checked here for its fatal exit status and message.
    local out, err = path.join(work_dir, "git.out"), path.join(work_dir, "git.err")
    local build = import("domains.build.process", {rootdir = base, anonymous = true})
    local code = build.guarded(ctx.host, function()
        local status = os.execv("git", {"--no-optional-locks", "-C", dir, "diff", "HEAD", "--binary", "--no-ext-diff"},
            {try = true, setenvs = {GIT_CONFIG_NOSYSTEM = "1", GIT_CONFIG_GLOBAL = settings},
             stdout = out, stderr = err})
        return status
    end)
    assert(code == 128, "expected Git's fatal exit 128, observed " .. tostring(code))
    local fatal = io.readfile(err):gsub("\r\n", "\n"):trim()
    assert(fatal ~= "", "Git gave no reason for its failure")
    assert(not fatal:find("GIT_CONFIG", 1, true), "Git refused the case's own configuration variables: " .. fatal)
    local problem
    try {function() evidence.diff(dir, settings) end, catch {function(errors) problem = tostring(errors) end}}
    assert(problem and problem:gsub("\r\n", "\n"):find(fatal, 1, true),
           "a failing Git was counted as a clean tree or refused for another reason: " .. tostring(problem))
    return true
end
