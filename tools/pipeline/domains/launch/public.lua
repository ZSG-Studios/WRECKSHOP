-- Public source pins, ordinary movement stage identity and the two resolved role graphs.
-- No caller-provided status rows, graph output, role paths or stage hashes are evidence.
local bytes = import("core.base.bytes", {anonymous = true})
local json = import("core.base.json", {anonymous = true})

local commands = {
    ["live-pin-snapshot"] = true, ["live-pin-verify"] = true,
    ["live-project-identity"] = true, ["role-graph"] = true
}

local function arguments(ctx, options)
    assert(commands[ctx.command], "unsupported public launch route %s", tostring(ctx.command))
    local flags, subject, seen = {}, nil, {}
    for name, value in pairs(ctx.flags or {}) do flags[name] = value end
    -- command_options.argv emits one optional subject followed by named options.
    for i, arg in ipairs(ctx.args or {}) do
        local name, value = arg:match("^%-%-([a-z0-9%-]+)=(.+)$")
        if name then
            assert(not seen[name] and (flags[name] == nil or flags[name] == value),
                   "duplicate or conflicting --%s", name)
            seen[name], flags[name] = true, value
        else
            assert(i == 1 and not arg:find("^%-"), "unexpected launch argument")
            subject = arg
        end
    end
    if ctx.command == "role-graph" then
        options.restrict(ctx.command, flags, subject, "", "offline inputs linker linker-sha256", false)
        local supplied = flags.linker ~= nil
        assert(supplied == (flags["linker-sha256"] ~= nil), "supply the reviewed linker and digest together")
        if supplied then
            assert(not ctx.inputs.Linker and not ctx.inputs.LinkerSha256, "duplicate native linker inputs")
            ctx.inputs.Linker, ctx.inputs.LinkerSha256 = flags.linker, flags["linker-sha256"]
        end
    else
        options.check_live(ctx.command, flags, subject)
    end
    if ctx.command == "live-pin-verify" then
        assert(type(flags.commit) == "string" and #flags.commit == 40 and flags.commit:match("^[0-9a-f]+$"),
               "expected the full reviewed commit")
    end
    for name in pairs(ctx.inputs) do
        assert(name == "Linker" or name == "LinkerSha256" or name == "Git" or name == "SDKROOT",
               "unexpected public launch input %s", name)
    end
    return flags, subject
end

local function capture(ctx, process, label, program, args)
    assert(path.is_absolute(program), "expected a native tool path")
    local argv = {program}
    for _, value in ipairs(args) do table.insert(argv, value) end
    local row = process.run(ctx, {argv = argv, cwd = ctx.root, dir = path.join(ctx.work_dir, label),
                                 timeout_ms = 120000})
    assert(row.code == 0 and type(row.stdout) == "string", "missing %s output", label)
    return row.stdout
end

-- SourceSha256 is the hash of the original compact ordered UTF-8 document.
-- Ordinal path sorting uses UTF-16 code units, including surrogate pairs.
local function ordinal(name)
    local units = {}
    for _, cp in utf8.codes(name) do
        if cp >= 0x10000 then
            cp = cp - 0x10000
            table.insert(units, string.format("%04x", 0xd800 + math.floor(cp / 1024)))
            cp = 0xdc00 + cp % 1024
        end
        table.insert(units, string.format("%04x", cp))
    end
    return table.concat(units)
end

local function quote_path(name)
    local escapes = {['"'] = '\\"', ["\\"] = "\\\\", ["\b"] = "\\b", ["\f"] = "\\f",
                     ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t"}
    local quoted = name:gsub('[%z\1-\31"\\]', function (c)
        return escapes[c] or string.format("\\u%04x", string.byte(c))
    end)
    quoted = quoted:gsub("\194\133", "\\u0085"):gsub("\226\128\168", "\\u2028"):gsub("\226\128\169", "\\u2029")
    return '"' .. quoted .. '"'
end

local function source_digest(commit, rows)
    local order, encoded = {}, {}
    for _, row in ipairs(rows) do order[row] = ordinal(row.Path) end
    table.sort(rows, function (a, b) return order[a] < order[b] end)
    for _, row in ipairs(rows) do
        table.insert(encoded, string.format('{"Path":%s,"Status":"%s","Length":%.0f,"Sha256":"%s"}',
                     quote_path(row.Path), row.Status, row.Length, row.Sha256))
    end
    local inputs = "[" .. table.concat(encoded, ",") .. "]"
    local canonical = '{"Commit":"' .. commit .. '","SourceInputs":' .. inputs .. '}'
    return hash.sha256(bytes(canonical)):upper(), inputs
end

function snapshot(ctx, process, env, pins, phase)
    assert(phase == nil or phase == "before" or phase == "after", "unknown source capture phase")
    local prefix = phase and ("source-" .. phase .. "-") or ""
    local function git(label, args)
        table.insert(args, 1, "--no-optional-locks")
        return capture(ctx, process, prefix .. label, env.git, args)
    end
    local function revision(label) return git(label, {"rev-parse", "HEAD"}):trim() end
    local function status(label)
        return git(label, {"status", "--porcelain=v1", "-z", "--untracked-files=all", "--no-renames", "--",
                           ".cargo", "Cargo.toml", "Cargo.lock", "xmake.lua", "game", "engine", "editor",
                           "assets", "addons", "experiences", "sdk", "tools"})
    end
    local commit = revision("head-before")
    assert(#commit == 40 and commit:match("^[0-9a-f]+$"), "expected a full source revision")
    assert(git("branch", {"branch", "--show-current"}):trim() == "main" and
           path.absolute(git("top", {"rev-parse", "--show-toplevel"}):trim()) == path.absolute(ctx.root),
           "live pins require the primary main checkout")
    local raw = status("status-before")
    assert(utf8.len(raw), "Git returned an invalid UTF-8 product path")
    local rows = pins.source_rows(ctx.root, raw)
    local sha, inputs = source_digest(commit, rows)
    assert(status("status-after") == raw and source_digest(commit, pins.source_rows(ctx.root, raw)) == sha and
           revision("head-after") == commit, "source changed while collecting product inputs")
    return {Commit = commit, SourceSha256 = sha, SourceInputs = json.mark_as_array(rows)}, inputs
end

function compact_pin(ctx,flags,mode)
    local sha = flags["compact-role-publication-sha256"]
    if sha == nil then return nil end
    local command = ctx.command
    assert(command == "live-stage" or command == "live-project-identity" or command == "live-pin-capture" or
           (command == "live-session" and mode == "EarlyMovement"),"Unsupported compact role selection")
    assert(ctx.host == "windows" and ctx.target == "windows" and ctx.host_arch == "x86_64" and
           ctx.target_arch == "x86_64" and not ctx.slot and not ctx.data_root and
           not os.getenv("WRECKSHOP_VALIDATION_SLOT"),"Compact roles require primary Windows x64")
    for _,key in ipairs({"trial-mode","trial-mismatch-sha256","trial-profile-sha256","trial-mismatch-release",
                         "trial-mismatch-release-sha256","incompatible-sha256","ordinary-full-fixture-sha256",
                         "contact-denial-fixture-sha256","variant","review-input"}) do
        assert(flags[key] == nil,"Compact roles cannot be combined with another role or fixture selection")
    end
    assert(type(sha) == "string" and #sha == 64 and sha:match("^[0-9A-F]+$"),
           "Expected uppercase compact role publication SHA-256")
    return sha
end

function bind_compact(ctx,env,sha)
    assert(not env.slot and (not env.compact_role_publication_sha256 or env.compact_role_publication_sha256 == sha),
           "Changed compact publication selection")
    if not sha then return end
    local build = import("tools.pipeline.core.build",{rootdir=ctx.root,anonymous=true})
    local selected = build.compact_roles(ctx,env,sha)
    local root = path.join(ctx.root,".data/build/live/compact-dev")
    assert(type(selected) == "table" and selected.client == path.join(root,"client/wreckshop.exe") and
           selected.server == path.join(root,"server/wreckshop.exe") and
           selected.worker == path.join(root,"server/wreckshop-worker.exe"),"Changed compact role paths")
    env.compact_role_publication_sha256,env.compact_role_images = sha,selected
end

function images(env, trial)
    if env.compact_role_publication_sha256 then
        assert(not trial,"Compact publication cannot select gameplay trial roles")
        return assert(env.compact_role_images,"Unbound compact role images")
    end
    local root = trial and path.join(env.role_root, "gameplay-trial") or env.role_root
    return {client = path.join(root, "client", "wreckshop" .. env.suffix),
            server = path.join(root, "server", "wreckshop" .. env.suffix),
            worker = path.join(root, "server", "wreckshop-worker" .. env.suffix)}
end

function stage_target(env)
    assert(env.host == env.target and env.host_arch == env.target_arch, "staging requires native roles")
    local arch = assert(({x86_64 = "x64", aarch64 = "arm64"})[env.target_arch], "unsupported stage architecture")
    return env.target .. "-" .. arch
end

function trial_route(ctx,env,run,mode)
    if not mode then return nil end
    assert(not os.getenv("WRECKSHOP_VALIDATION_SLOT"), "Gameplay trial uses primary staged roles")
    local routing = import("tools.pipeline.domains.launch.trial_routing",{rootdir=ctx.root,anonymous=true})
    local root = path.relative(env.role_root,ctx.root):gsub("\\","/")
    assert(root:match("^%.data/") and not root:find("%.%.") and not root:find(":"), "Trial roles must be workspace-local")
    return assert(routing.route(mode,run,env.suffix,root))
end

local function identity(ctx, env, pins, subject, flags)
    local roles, manifest = {}, path.absolute(subject,ctx.root)
    local compact = compact_pin(ctx,flags)
    bind_compact(ctx,env,compact)
    ctx.launch_record.trialMode = flags["trial-mode"]
    ctx.launch_record.trialMismatch = flags["trial-mismatch-sha256"]
    local trial = trial_route(ctx,env,path.filename(path.directory(path.directory(manifest))),flags["trial-mode"])
    for role, file in pairs(images(env,trial)) do roles[role] = path.relative(file, ctx.root):gsub("\\", "/") end
    local stage = pins.verify_stage(ctx.root,manifest,roles,stage_target(env),trial,nil,compact)
    local value = stage.ProjectIdentity
    value.CompactRolePublicationSha256 = compact
    if trial then
        local profiles = import("tools.pipeline.domains.launch.trial_profile",{rootdir=ctx.root,anonymous=true})
        if flags["trial-mismatch-sha256"] then
            local image = pins.file_identity(path.join(ctx.root,trial.mismatchClient))
            assert(image.length > 0 and image.sha256 == flags["trial-mismatch-sha256"]:upper()
                and image.sha256 ~= stage.ArtifactSha256.client, "Mismatch image differs from reviewed selection")
            value = pins.project_identity(path.join(path.directory(manifest),"movement"),stage.Files,trial.mismatchSchema,trial)
            value.TrialMismatchSha256 = image.sha256
        end
        value.TrialProfile = profiles.capture(ctx.root,trial,pins)
    end
    if flags["protocol-sha256"] then pins.verify_identity(value, flags["protocol-sha256"]) end
    return value
end

local function role_graph(ctx, process, env, graph)
    local version = capture(ctx, process, "compiler", env.rustc, {"-vV"})
    local hosts, releases = 0, 0
    for line in version:gmatch("[^\r\n]+") do
        if line:find("^host: ") then
            assert(line == "host: " .. env.target_triple, "wrong role graph compiler host")
            hosts = hosts + 1
        elseif line:find("^release: ") then
            assert(line == "release: " .. env.version, "wrong role graph compiler release")
            releases = releases + 1
        end
    end
    assert(hosts == 1 and releases == 1, "incomplete compiler identity")
    local function tree(role)
        local args = graph.cargo_arguments(role, env.target_triple, ctx.offline)
        local raw = capture(ctx, process, "tree-" .. role, env.cargo, args)
        local lines = {}
        raw = raw:gsub("\r\n", "\n"):gsub("\n$", "")
        for line in (raw .. "\n"):gmatch("([^\n]*)\n") do table.insert(lines, line) end
        return lines
    end
    local server = tree("server")
    local client = tree("client")
    local checked = graph.analyze(ctx.root, server, client)
    local files = images(env)
    return {target = env.target_triple, expectedImages = {client = files.client, server = files.server},
            server = server, client = client, clientControl = json.mark_as_array(checked.client_control),
            typeOnly = json.mark_as_array(checked.type_only)}
end

function run(ctx)
    local modules = {rootdir = ctx.root, anonymous = true}
    ctx.inputs = ctx.inputs or {}
    local options = import("tools.pipeline.core.command_options", modules)
    local flags, subject = arguments(ctx, options)
    assert(path.is_absolute(ctx.work_dir) and os.isdir(ctx.work_dir) and not os.islink(ctx.work_dir)
        and type(ctx.cancelled) == "function" and not ctx.cancelled(), "Missing or cancelled launch workspace")
    local process = import("tools.pipeline.domains.launch.process", modules)
    local env = process.environment(ctx)
    local result
    if ctx.command == "role-graph" then
        result = role_graph(ctx, process, env, import("tools.pipeline.domains.launch.graph", modules))
    else
        local pins = import("tools.pipeline.domains.launch.pins", modules)
        if ctx.command == "live-project-identity" then
            result = identity(ctx, env, pins, subject, flags)
        else
            local inputs
            result, inputs = snapshot(ctx, process, env, pins)
            if ctx.command == "live-pin-verify" then
                pins.verify_source(result, flags.commit, flags["source-sha256"])
                return true
            end
            print('{"Commit":"%s","SourceSha256":"%s","SourceInputs":%s}', result.Commit, result.SourceSha256, inputs)
            return result
        end
    end
    print("%s", json.encode(result, {pure = true}))
    return result
end
