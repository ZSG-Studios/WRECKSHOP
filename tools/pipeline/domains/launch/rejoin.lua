-- Keep the scripts actually passed to the two clients separate from the
-- registry's expectations. No observed frame or exit is inferred from a step.
local dir = path.join(os.scriptdir(),"../gameplay")
local materialize = import("plan.materialize",{rootdir=dir,anonymous=true})
local sources = import("session.sources",{rootdir=dir,anonymous=true})
local collector = import("session.rejoin_collection",{rootdir=dir,anonymous=true})
local names = {B="BOriginal",BClean="BReplacement"}

function script(state,role,attempt,file,launched)
    if role == "Host" then
        assert(not file,"Unexpected script on the rejoin Host")
        return
    end
    local name = assert(names[role],"Unexpected rejoin client")
    state.Scripts = state.Scripts or {}
    assert(not state.Scripts[name] and launched and launched.Role == role and launched.Attempt == attempt and
        launched.Script == file and type(file) == "string" and sources.pin(launched.ScriptSha256),
        "Missing or repeated actual rejoin script")
    state.Scripts[name] = {path=file,sha256=launched.ScriptSha256,attempt=attempt}
end

function compose(ctx,input,joined,roles,retained,plan,data)
    local actual = assert(ctx.rejoinObserved and ctx.rejoinObserved.Scripts,"Missing rejoin script observations")
    local declared = input.registry.Variants[input.variant]
    assert(plan.ProofId == input.variant and plan.AnchorTick == joined.anchorTick and
        plan.TimeoutSeconds == input.registry.TimeoutSeconds and data.is_array(plan.Steps) and
        #plan.Steps == #declared.steps,"Rejoin plan differs from the reviewed variant")
    local seen = {}
    for index,step in ipairs(declared.steps) do
        if step.Action == "Start" and step.Role ~= "Host" then
            local name = step.Role
            local observed, start = actual[name], plan.Steps[index]
            assert(not seen[name] and observed and observed.attempt == step.Attempt and
                start.Role == name and start.Action == "Start" and start.Attempt == observed.attempt and
                start.ScriptSha256 == observed.sha256,"Different original rejoin script or attempt")
            local bytes = sources.read(observed.path,observed.sha256)
            assert(bytes == materialize.script(declared.scripts[name],joined.anchorTick),
                "Original rejoin script differs from the reviewed controls")
            seen[name] = observed.sha256
        end
    end
    assert(seen.BOriginal and seen.BReplacement,"Missing one of the two original rejoin scripts")
    joined.variantScriptSha256 = seen
    collector.compose(ctx,input,joined,roles,retained,plan,data)
end
