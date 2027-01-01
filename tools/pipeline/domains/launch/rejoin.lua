-- Keep the original client input arguments separate from the
-- registry's expectations. No observed frame or exit is inferred from a step.
local dir = path.join(os.scriptdir(),"../gameplay")
local materialize = import("plan.materialize",{rootdir=dir,anonymous=true})
local sources = import("session.sources",{rootdir=dir,anonymous=true})
local collector = import("session.rejoin_collection",{rootdir=dir,anonymous=true})
local clients = {
    A={name="A",attempt=1}, B={name="BOriginal",attempt=1}, BClean={name="BReplacement",attempt=2}
}
local input_modes = {
    ["crash-rejoin-inside-timeout"]={A="passive",BOriginal="scripted",BReplacement="scripted"},
    ["crash-rejoin-moving-owner"]={A="scripted",BOriginal="passive",BReplacement="scripted"},
    ["concurrent-same-player"]={BOriginal="scripted",BReplacement="scripted"}
}

function requires_exit_clock(variant, role, attempt)
    return role == "B" and attempt == 1 and
        (variant == "crash-rejoin-inside-timeout" or variant == "crash-rejoin-moving-owner")
end

function verify_original_exit(work_dir, old, data)
    assert(old and old.role == "B" and old.attempt == 1 and old.stop == "Crash" and old.closed == true and
        old.exit ~= 0 and old.code == old.exit and sources.pin(old.exitSha256) and
        sources.positive(old.exitObservedQpc) and sources.positive(old.exitQpcHz), "Missing original B exit clock proof")
    local marker = path.join(work_dir,"B","exit.json")
    local original = data.decode(sources.read(marker,old.exitSha256),"original B exit")
    assert(original.schema == 1 and original.pid == old.pid and original.capture == old.capture and
        original.code == old.exit and original.birthId == old.birthId and original.exitTime == old.exitTime and
        original.startedAt == old.startedAt and original.exitedAt == old.exitedAt and
        original.exitObservedQpc == old.exitObservedQpc and original.exitQpcHz == old.exitQpcHz,
        "Original B exit clock proof changed")
end

-- The reviewed role order selects whether the concurrent plan has A.
local function client_mode(variant, name)
    if variant == "concurrent-same-player" and name == "A" then return "passive" end
    return input_modes[variant][name]
end

function script(state,role,attempt,file,launched)
    if role == "Host" then
        assert(not file,"Unexpected script on the rejoin Host")
        return
    end
    local client = assert(clients[role],"Unexpected rejoin client")
    local mode = client_mode(state.ProofId,client.name)
    state.Scripts = state.Scripts or {}
    assert(mode and attempt == client.attempt and not state.Scripts[client.name],
        "Unexpected or repeated rejoin client input arguments")
    if mode == "passive" then
        assert(not file and (not launched or (not launched.Script and not launched.ScriptSha256)),
            "Unexpected script on passive rejoin client")
        state.Scripts[client.name] = {attempt=attempt}
    else
        assert(launched and launched.Role == role and launched.Attempt == attempt and
            launched.Script == file and type(file) == "string" and sources.pin(launched.ScriptSha256),
            "Missing actual rejoin script")
        state.Scripts[client.name] = {path=file,sha256=launched.ScriptSha256,attempt=attempt}
    end
end

function compose(ctx,input,joined,roles,retained,plan,data)
    local actual = assert(ctx.rejoinObserved and ctx.rejoinObserved.Scripts,"Missing rejoin script observations")
    local declared = input.registry.Variants[input.variant]
    assert(plan.ProofId == input.variant and plan.AnchorTick == joined.anchorTick and
        plan.TimeoutSeconds == input.registry.TimeoutSeconds and data.is_array(plan.Steps) and
        #plan.Steps == #declared.steps,"Rejoin plan differs from the reviewed variant")
    local modes = input_modes[input.variant]
    local matched, seen = {}, {}
    for index,step in ipairs(declared.steps) do
        if step.Action == "Start" and step.Role ~= "Host" then
            local name = step.Role
            local observed, start = actual[name], plan.Steps[index]
            local mode = client_mode(input.variant,name)
            assert(mode and not matched[name] and observed and observed.attempt == step.Attempt and
                start.Role == name and start.Action == "Start" and start.Attempt == observed.attempt and
                start.ScriptSha256 == observed.sha256,"Different original rejoin input or attempt")
            local script = declared.scripts[name]
            if mode == "scripted" then
                assert(script and observed.sha256,"Missing reviewed rejoin script")
                local bytes = sources.read(observed.path,observed.sha256)
                assert(bytes == materialize.script(script,joined.anchorTick),
                    "Original rejoin script differs from the reviewed controls")
                seen[name] = observed.sha256
            else
                assert(not script and not observed.sha256,"Passive rejoin client has a script")
            end
            matched[name] = true
        end
    end
    for name in pairs(modes) do
        assert(matched[name],"Missing reviewed rejoin client " .. name)
    end
    for name in pairs(actual) do
        assert(matched[name],"Unexpected original rejoin client " .. name)
    end
    if requires_exit_clock(input.variant,"B",1) then
        verify_original_exit(ctx.work_dir,roles.B,data)
    end
    joined.variantScriptSha256 = seen
    collector.compose(ctx,input,joined,roles,retained,plan,data)
end
