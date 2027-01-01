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

-- Include only an independently supplied, pinned setup. An observed slot
-- and the eventual closed lifetime are separate facts gathered during play.
function setup(root,flags,source,hook,data)
    local fixture = flags["contact-denial-fixture-sha256"]
    assert(not flags["trial-mode"] and fixture == plan.vector().originalSha256 and
        path.absolute(flags["scenario-file"],root) == path.join(root,"tools/pipeline/domains/gameplay/plan/stock.json"),
        "Contact setup requires the reviewed vector and ordinary stock scenario")
    local file = path.absolute(flags["review-input"],root)
    local raw,sha = src.read(file,flags["review-input-sha256"]:upper(),false,65536)
    local review = data.decode(raw,"original contact setup review")
    assert(data.is_object(review) and review.SchemaVersion == 1 and review.Kind == "ReviewedOriginalGameSetup" and
        review.SourceSha256 == source and review.HookSha256 == hook and review.VectorSha256 == fixture and
        review.PlayerA == 1 and review.PlayerB == 2,"Contact setup refers to different inputs")
    local result = {}
    for _,key in ipairs({"SchemaVersion","Kind","SourceSha256","HookSha256","VectorSha256","PlayerA","PlayerB",
                         "StartupRef","OwnerReleaseRef","SlotReviewRef"}) do
        local value = review[key]
        if key:sub(-3) == "Ref" then
            assert(type(value) == "string" and value:match("%S") and #value <= 512,"Missing contact setup reference")
        end
        result[key] = value
    end
    return result,sha
end

local function read(data,ref)
    assert(data.is_object(ref) and src.pin(ref.Sha256),"Missing original contact reference")
    local raw = src.read(ref.Path,ref.Sha256,false,67108864)
    return data.decode(raw,ref.Path)
end

-- The retained A prefix is a snapshot. Resolve its observed commit against
-- the launcher-owned authority stream before the passive client can start.
local function verify_anchor(root,data,anchor,ref)
    local file = path.join(root,"Host.trace.jsonl.authority.jsonl")
    assert(src.pin(ref.Sha256) and os.isfile(file) and not os.islink(file),
        "Missing original active contact authority")
    local prefix = src.read(ref.Path,ref.Sha256,false,67108864)
    local live = io.readfile(file,{encoding="binary"})
    assert(prefix:sub(-1) == "\n" and live:sub(1,#prefix) == prefix,
        "Contact authority differs from retained prefix")
    local found
    for i,row in ipairs(src.rows(prefix,data)) do
        if row.kind == "laneCommit" and row.tick == anchor.ObservedTick then
            assert(not found and row.sequence == i-1 and row.snapshotStatus == "observed" and
                   anchor.HostObservationRef == file..":"..i,"Different original contact authority line")
            found = true
        end
    end
    assert(found,"Missing contact anchor in original Host stream")
end

-- Both observations are saved before the next role can be requested.
function barrier(state,proof,root)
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
        -- Revalidate the retained Host document before accepting original A.
        read(state.data,state.host)
        local scenario = state.scenario
        verify_anchor(root,state.data,scenario.Anchor,original.Authority)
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

function compose(state,joined,roles,retained,data,record)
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
    local clock = import("contact_clock",{rootdir=os.scriptdir(),anonymous=true})
    clock.bind(record,selection,closed,result.CausalEvidence)
    joined.contact = {fixture=state.fixture,host=state.host,opening=state.opening,closed=retained.contact,
        captureRef=result.CaptureRef,guestVerdict=result.GuestVerdict}
end
