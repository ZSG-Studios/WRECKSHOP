-- Public part of the independent ContactDenial selection. Only the fixed
-- session provider can supply reviewed setup and admit actual roles. The
-- caller keeps one lossless reader for the original Host and both clients.
local gameplay = path.join(os.scriptdir(),"../gameplay")
local opts = {rootdir=gameplay,anonymous=true}
local src = import("session.sources",opts)
local plan = import("contact.plan",opts)
local identity = import("session.identity",opts)

function selected(fixture,core)
    assert(fixture == plan.vector().originalSha256,"Wrong reviewed ContactDenial fixture")
    return {fixture=fixture,data=identity.codec(gameplay,core)}
end

local function read(data,ref)
    assert(data.is_object(ref) and src.pin(ref.Sha256),"Missing original contact reference")
    local raw = src.read(ref.Path,ref.Sha256,false,67108864)
    return data.decode(raw,ref.Path)
end

-- Both observations are saved before the next role can be requested.
function barrier(state,proof)
    local ref = proof.contact
    assert(ref and ref.Sha256 == proof.sha256,"Unbound contact barrier")
    local original = read(state.data,ref)
    if proof.name == "host-ready" then
        assert(proof.role == "Host" and not state.host and original.Selection.VectorSha256 == state.fixture,
            "Missing original contact selection")
        local encounter,why = plan.caller(original.Selection,original.Anchor)
        assert(encounter,why)
        state.host,state.scenario = {Path=ref.Path,Sha256=ref.Sha256},encounter
    else
        assert(proof.name == "contact-a-owned" and proof.role == "A" and state.script and not state.opening,
            "Original A ownership required before B")
        assert(original.Script.Path == state.script and original.Script.Sha256 == state.scriptSha256,
            "Contact opening uses a different script")
        local scenario = state.scenario
        state.passive = src.contact_originals(state.data,scenario.Selection,scenario.Anchor,original)
        state.opening = {Path=ref.Path,Sha256=ref.Sha256}
    end
end

function request(state,role,attempt,file,launched)
    assert(attempt == 1,"Unexpected repeated contact role")
    if role == "Host" then
        assert(not file and not state.host,"Unexpected contact Host script")
    elseif role == "A" then
        local script = assert(state.scenario,"Missing original Host observation").Plan.ClientA
        assert(file and launched and launched.ScriptSha256 == script.Sha256 and
            src.read(file,script.Sha256) == script.Bytes,"Contact script differs from observed anchor")
        state.script,state.scriptSha256 = file,script.Sha256
    else
        assert(role == "B" and not file and state.opening and state.passive and state.passive.Role == "B",
            "Passive B requires the original A slot")
    end
end

function compose(state,joined,roles,retained,data)
    local first = read(data,state.host)
    local opening = read(data,state.opening)
    local closed = read(data,retained.contact)
    local selection,anchor = first.Selection,first.Anchor
    assert(selection.RunId == joined.runId and selection.Session == joined.sessionId and
        selection.HostProcess == roles.Host.identity and selection.VectorSha256 == state.fixture and
        anchor.AnchorTick == joined.anchorTick and opening.Registration.Process == roles.A.identity and
        closed.Script.Path == state.script and closed.Script.Sha256 == state.scriptSha256 and
        closed.Authority.Sha256 == joined.logSha256[roles.Host.authority],
        "Contact originals differ from launched session")
    local children = assert(closed.Lifetime.Children,"Missing original contact process records")
    for participant,role in pairs({Host="Host",["A:1"]="A",["B:1"]="B"}) do
        local child = assert(children[participant],"Missing contact participant")
        assert(child.NativePid == roles[role].pid and child.Process == roles[role].identity,
            "Contact lifetime differs from the launched participant")
    end
    for _,role in ipairs({"A","B"}) do
        local r,e = roles[role],closed[role]
        assert(e.Registration.Process == r.identity and e.Log.Sha256 == joined.logSha256[r.log] and
            e.Capture.Sha256 == joined.logSha256[r.trace],"Contact client differs from original role")
    end
    local result = src.contact_originals(data,selection,anchor,opening,closed)
    joined.contact = {fixture=state.fixture,host=state.host,opening=state.opening,closed=retained.contact,
        captureRef=result.CaptureRef,guestVerdict=result.GuestVerdict}
end
