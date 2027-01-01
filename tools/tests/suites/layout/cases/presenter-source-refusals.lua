function check(ctx, row, work_dir)
    local presenter = "game/client/play/presenter_order.rs"
    local adapter = "tools/pipeline/domains/gameplay/contact/presenter.lua"
    local suite = "tools/tests/suites/gameplay-contact-presenter"
    local fixture = {root = path.join(work_dir, "presenter-sources")}
    local protected = import("lib.lua.pcall", {anonymous = true})

    local function copy_source(file)
        local target = path.join(fixture.root, file)
        os.mkdir(path.directory(target))
        os.cp(path.join(ctx.root, file), target)
    end

    local function missing_source(file, check_source, message)
        local target = path.join(fixture.root, file)
        assert(os.isfile(target), "Missing fixture before removal: " .. file)
        os.rm(target)
        local ok, reason = protected(check_source)
        assert(not ok and tostring(reason):find(message, 1, true),
               "Expected refusal for " .. file .. ": " .. tostring(reason))
        copy_source(file)
    end

    local manifest = ctx.registry.read(path.join(ctx.root, suite))
    for _, file in ipairs({presenter, adapter, suite .. "/suite.json", suite .. "/run.lua"}) do
        copy_source(file)
    end
    for _, case in ipairs(manifest.cases) do
        copy_source(suite .. "/" .. case.file)
    end

    for _, file in ipairs({presenter, adapter}) do
        local function check_source()
            return ctx.layout.source(fixture, file)
        end
        check_source()
        missing_source(file, check_source, "Missing source file: " .. file)
        check_source()
    end

    local function check_suite()
        return ctx.registry.read(path.join(fixture.root, suite))
    end
    assert(check_suite().manifest_digest == manifest.manifest_digest, "Changed presenter fixture manifest")
    missing_source(suite .. "/run.lua", check_suite,
                   "Missing or misnamed source for gameplay-contact-presenter [run.lua]")
    assert(check_suite().manifest_digest == manifest.manifest_digest, "Changed restored presenter manifest")
    return true
end
