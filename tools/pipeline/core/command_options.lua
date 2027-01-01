-- Keep command-line authority separate from domain inputs. Never interpret shell text.
local compact_option = "compact-role-publication-sha256"
local live = {
    ["live-session"] = {"connection-hooks pins-file",
        "mode bind label timeout-seconds variant variant-registry-file variant-registry-sha256 " ..
        "incompatible-sha256 contact-denial-fixture-sha256 ordinary-full-fixture-sha256 " .. compact_option},
    ["live-stage"] = {"guest-sha256", "trial-mode " .. compact_option},
    ["live-pin-snapshot"] = {"", "", false},
    ["live-pin-verify"] = {"commit source-sha256", "", false},
    ["live-project-identity"] = {"", "protocol-sha256 trial-mode trial-mismatch-sha256 " .. compact_option},
    ["live-pin-capture"] = {"commit source-sha256 scenario-file connection-hooks hook-sha256 protocol-sha256",
        "trial-mode trial-profile-sha256 trial-mismatch-release trial-mismatch-release-sha256 " ..
        "contact-denial-fixture-sha256 review-input review-input-sha256 " .. compact_option},
    ["live-normalize"] = {"log-directory", "interruption-receipt peer-expiry-receipt " ..
        "full-display-review-input full-display-review-input-sha256 review-input review-input-sha256"},
    ["live-rejoin-review"] = {"offline review-input review-input-sha256"},
    ["live-gameplay-review"] = {"offline review-input review-input-sha256"},
    ["live-rendering-review"] = {"offline review-input review-input-sha256"},
    ["live-compare"] = {}, ["live-performance"] = {}, ["live-frames"] = {"", "role"}
}

function compact_windows(ctx)
    assert(ctx.host == "windows" and ctx.target == "windows" and ctx.host_arch == "x86_64"
           and ctx.target_arch == "x86_64" and ctx.can_execute == true
           and not ctx.slot and not ctx.data_root and not ctx.slot_fixture,
           "Compact role publication requires primary Windows x64")
end

function compact_digest(value)
    assert(type(value) == "string" and #value == 64 and value:match("^%x+$"),
           "Expected 64 hexadecimal digits for --compact-role-publication-sha256")
    return value:upper()
end

local variants = {["crash-rejoin-inside-timeout"]=true, ["concurrent-same-player"]=true, ["crash-rejoin-moving-owner"]=true}
local modes = {Full=true, EarlyMovement=true, RejoinVariant=true, Protocol=true, OfflineLocal=true,
    LaneLimit=true, GameplayZero=true, GameplayImpaired=true, ContactDenial=true, H11=true,
    PendingConnection=true, Steady=true}

function restrict(command, flags, subject, required, optional, positional)
    local accepted = {["target-os"]=true, ["target-arch"]=true}
    if subject and (not subject:match("%S") or subject:match("^%s*%-")) then raise("Invalid subject for %s", command) end
    if positional ~= "optional" and (subject ~= nil) ~= positional then
        raise("Unexpected or missing subject for %s", command)
    end
    for key in (required or ""):gmatch("%S+") do
        if not flags[key] then raise("Missing --%s for %s", key, command) end
        accepted[key] = true
    end
    for key in (optional or ""):gmatch("%S+") do accepted[key] = true end
    for key, value in pairs(flags) do
        if not accepted[key] then raise("Unexpected --%s for %s", key, command) end
        if key:match("%-sha256$") and (type(value) ~= "string" or #value ~= 64 or not value:match("^%x+$")) then
            raise("Expected 64 hexadecimal digits for --%s", key)
        end
    end
end

local function coupled(flags, enabled, names)
    for key in names:gmatch("%S+") do
        if (flags[key] ~= nil) ~= enabled then raise("Missing or inapplicable --%s", key) end
    end
end

-- These providers obtain a host compiler through Build. Keep their tool
-- inputs off scenario argv and out of the second Launch evidence check.
local tools = {
    ["live-stage"]=true, ["live-pin-snapshot"]=true, ["live-pin-verify"]=true,
    ["live-project-identity"]=true, ["live-pin-capture"]=true,
    ["live-performance"]=true, ["live-frames"]=true, ["live-rendering-review"]=true,
    ["role-graph"]=true, ["play-client"]=true, ["play-server"]=true, run=true, catalog=true
}

function reviewed_linker(inputs)
    local linker, digest = inputs.Linker, inputs.LinkerSha256
    assert(type(linker) == "string" and not linker:find("%z") and path.is_absolute(linker) and
           type(digest) == "string" and #digest == 64 and digest:match("^%x+$"),
           "Expected an absolute Linker and reviewed LinkerSha256 together")
    assert(os.isfile(linker) and hash.sha256(linker):upper() == digest:upper(), "Native linker pin mismatch")
    if inputs.SDKROOT ~= nil then
        assert(type(inputs.SDKROOT) == "string" and not inputs.SDKROOT:find("%z") and
               path.is_absolute(inputs.SDKROOT) and os.isdir(inputs.SDKROOT), "Expected an absolute Apple SDK directory")
    end
    return digest:upper()
end

local function host_inputs(ctx, flags, allow_git)
    assert(ctx.can_execute == true and ctx.host == ctx.target and ctx.host_arch == ctx.target_arch,
           "Launch tools require the native host and target")
    local backend = import("launch", {rootdir=path.join(ctx.root,"tools/pipeline/backends",ctx.host), anonymous=true})
    local binding = backend.fixture_inputs()
    local inputs = ctx.inputs
    for key, value in pairs(inputs) do
        assert(type(value) == "string" and value:match("%S") and not value:find("%z"), "Invalid host tool input")
        assert((binding.external_linker and (key == "Linker" or key == "LinkerSha256")) or
               (binding.apple_sdk and key == "SDKROOT") or (allow_git and not binding.external_linker and key == "Git"),
               "Unexpected host tool input " .. key)
    end
    local cli = flags.linker ~= nil or flags["linker-sha256"] ~= nil or flags.sdkroot ~= nil
    if cli then
        assert(binding.external_linker and not flags.inputs and not ctx.input_file and
               not inputs.Linker and not inputs.LinkerSha256 and not inputs.SDKROOT, "Duplicate or unsupported host tools")
        assert(flags.sdkroot == nil or binding.apple_sdk, "Unexpected --sdkroot")
        inputs.Linker, inputs.LinkerSha256, inputs.SDKROOT = flags.linker, flags["linker-sha256"], flags.sdkroot
    end
    if binding.external_linker then inputs.LinkerSha256 = reviewed_linker(inputs) end
    if inputs.Git then assert(path.is_absolute(inputs.Git) and os.isfile(inputs.Git), "Expected an absolute Git path") end
    local evidence = {}
    for key, value in pairs(flags) do
        if key ~= "inputs" and key ~= "linker" and key ~= "linker-sha256" and key ~= "sdkroot" then
            evidence[key] = value
        end
    end
    return evidence
end

function launch_inputs(ctx, flags)
    local command = ctx.command
    if not tools[command] then return flags end
    return host_inputs(ctx, flags, command ~= "live-frames" and command ~= "live-performance" and
                       command ~= "live-rendering-review")
end

-- Only selected host-native fixture producers receive toolchain inputs.
local native = {
    ["launch-fixtures"]=true, ["rendering-display"]=true, ["rendering-performance"]=true,
    ["rendering-frame-evidence"]=true, ["rendering-frames"]=true, ["rendering-timing"]=true,
    ["rendering-physics"]=true, ["gameplay-rejoin"]=true, ["gameplay-replacement"]=true,
    ["gameplay-simulator"]=true
}

function fixture_inputs(ctx, flags, selectors)
    local inputs, evidence = {}, nil
    for _, name in ipairs(selectors) do
        if native[name] then
            evidence = evidence or host_inputs(ctx, flags, false)
            inputs[name] = table.copy(ctx.inputs)
        end
    end
    if evidence then ctx.inputs = inputs end
    return evidence or flags
end

-- A focused simulator or rejoin refusal can complete before native startup.
-- Those coordinators decide whether to build. Full selections always build.
function check_suite_tools(ctx, plan, inputs, plans)
    local name = plan.name
    if not native[name] then return end
    local required = plan.scope == "suite" or (name ~= "gameplay-simulator" and name ~= "gameplay-rejoin")
    if name == "launch-fixtures" and plan.scope == "case" then
        local data = import("tools.pipeline.core.data", {rootdir=ctx.root, anonymous=true})
        local producers = import("tools.pipeline.core.slot_producers", {rootdir=ctx.root, anonymous=true})
        required = false
        -- All selections of one suite share an input object. A sibling
        -- selection may require the pair even when this case is data only.
        for _, selected in ipairs(plans) do
            if selected.name == name then
                local row = selected.cases[1]
                local spec = data.read(path.join(selected.suite_dir, row.file))
                local siblings = producers.producer_inventory(spec, row.id)
                if siblings then
                    for _, sibling in ipairs(siblings) do
                        if native[sibling.name] then required = true end
                    end
                end
            end
        end
    end
    local tools = {Linker=inputs.Linker, LinkerSha256=inputs.LinkerSha256, SDKROOT=inputs.SDKROOT}
    if not required and table.empty(tools) then return end
    if not required and name == "launch-fixtures" then raise("Unexpected tools for a data-only fixture") end
    local request = table.copy(ctx)
    request.inputs = tools
    host_inputs(request, {}, false)
end

-- Xmake keeps only the last value of a repeated long option. Read the
-- original argument vector for uniqueness without logging any values.
function unique(argv)
    local seen = {}
    for _, arg in ipairs(argv) do
        if arg == "--" then break end
        local key = arg:match("^%-%-([%w%-]+)[=:]") or arg:match("^%-%-([%w%-]+)$")
        if key then
            assert(not seen[key], "Repeated --" .. key)
            seen[key] = true
        end
    end
end

-- Xmake converts yes/no and y/n to booleans even for value options.
-- Never let an explicit value disappear and select a default role or mode.
local switches = {offline=true, steam=true, rebuild=true, fetch=true, diagnostic=true}

function value(key, supplied)
    if supplied == nil then return nil end
    if switches[key] then
        assert(supplied == true, "Expected a switch for --" .. key)
    else
        assert(type(supplied) == "string" and supplied:match("%S") and not supplied:find("%z"),
               "Expected a string for " .. key)
    end
    return supplied
end

function check_live(command, flags, subject)
    local rule = live[command]
    if not rule then raise("Unknown live command") end
    restrict(command, flags, subject, rule[1], rule[2], rule[3] ~= false)
    local trial = flags["trial-mode"]
    if flags[compact_option] then
        assert(not trial and not flags["trial-mismatch-sha256"] and
               not flags["contact-denial-fixture-sha256"] and not flags["review-input"] and
               not flags["review-input-sha256"] and
               (command ~= "live-session" or flags.mode == "EarlyMovement"),
               "Compact publication requires ordinary EarlyMovement role inputs")
    end
    if trial and trial ~= "GameplayZero" and trial ~= "GameplayImpaired" then raise("Invalid --trial-mode") end
    if command == "live-session" then
        local mode = flags.mode
        if mode and not modes[mode] then raise("Unsupported live mode") end
        coupled(flags, mode == "ContactDenial", "contact-denial-fixture-sha256")
        coupled(flags, mode == "Protocol", "incompatible-sha256")
        coupled(flags, mode == "RejoinVariant", "variant variant-registry-file variant-registry-sha256")
        if mode == "RejoinVariant" and (not variants[flags.variant] or flags["variant-registry-file"]:match("^%s*%-")) then
            raise("Expected a supported variant and reviewed registry")
        end
        if flags["ordinary-full-fixture-sha256"] and mode ~= "Full" then raise("Explicit --mode=Full required") end
    elseif command == "live-pin-capture" then
        coupled(flags, trial ~= nil, "trial-profile-sha256 trial-mismatch-release trial-mismatch-release-sha256")
        local contact = flags["contact-denial-fixture-sha256"] ~= nil
        local reviewed = flags["review-input"] ~= nil or flags["review-input-sha256"] ~= nil
        coupled(flags, contact or reviewed, "review-input review-input-sha256")
        if trial and (contact or reviewed) then raise("Separate ordinary setup and gameplay trial pins required") end
    elseif command == "live-project-identity" and flags["trial-mismatch-sha256"] and not trial then
        raise("Trial mismatch requires --trial-mode")
    elseif command == "live-normalize" then
        local full = flags["full-display-review-input"] ~= nil
        local denial = flags["review-input"] ~= nil
        coupled(flags, full, "full-display-review-input-sha256")
        coupled(flags, denial, "review-input-sha256")
        if full and denial then raise("Cannot combine Full display and AddonDenial reviews") end
    elseif command == "live-rejoin-review" and not variants[subject] then
        raise("Unsupported rejoin proof")
    elseif command == "live-gameplay-review" and subject ~= "draft" and subject ~= "extract" and subject ~= "compare" then
        raise("Unsupported gameplay review phase")
    elseif command == "live-rendering-review" and subject ~= "full-display" and
           subject ~= "viewer-display" and subject ~= "h11-public" then
        raise("Unsupported rendering review")
    end
end

function argv(flags, subject)
    local args, names = {}, {}
    if subject then table.insert(args, subject) end
    for key in pairs(flags) do
        if key ~= "target-os" and key ~= "target-arch" and key ~= "inputs" and key ~= "offline" then
            table.insert(names, key)
        end
    end
    table.sort(names)
    for _, key in ipairs(names) do
        local value = flags[key]
        if key == "incompatible-sha256" or key == "variant-registry-sha256" or
           key == "contact-denial-fixture-sha256" or key == "ordinary-full-fixture-sha256" then
            value = value:upper()
        end
        table.insert(args, "--" .. key .. (value == true and "" or "=" .. value))
    end
    return args
end
