-- Join evidence only after the three participants close. The independent
-- observer is still live here. Its final endpoint is required by contact.compose.
local here = os.scriptdir()
local src = import("sources",{rootdir=path.join(here,"../gameplay/session"),anonymous=true})
local inputs = import("contact_inputs",{rootdir=here,anonymous=true})
local lifetime = import("contact_lifetimes",{rootdir=here,anonymous=true})
local null = import("core.base.json",{anonymous=true}).purenull

local function read(data,ref,expected)
    assert(data.is_object(ref) and src.pin(ref.Sha256) and (not expected or ref.Path == expected),
        "Missing or mismatched original contact source")
    local raw = src.read(ref.Path,ref.Sha256,false,67108864)
    local value = data.decode(raw,ref.Path)
    assert(data.is_object(value),"Expected an original contact evidence object")
    return value
end

local function same(a,b,keys)
    for _,key in ipairs(keys) do
        assert(a[key] ~= nil and a[key] == b[key],"Different original contact " .. key)
    end
end

local function evidence(data,original,pending,root)
    local source = original.CueCoverage
    local cue = read(data,source,path.join(root,"contact-cue-coverage.json"))
    assert(cue.Complete == true and cue.DeniedReadRef == null and cue.RestoredReadRef == null and
           original.CueCoverageRef == source.Path.."@"..source.Sha256,
           "Missing complete original contact cue coverage")
    same(cue.Authority,pending.Authority,{"Path","Sha256"})
    for _,role in ipairs({"A","B"}) do
        same(cue.Clients[role].Log,pending[role].Log,{"Path","Sha256"})
        same(cue.Clients[role].Capture,pending[role].Capture,{"Path","Sha256"})
    end
    -- A physical contact or a missing cue cannot stand in for either actual read.
    local observed = read(data,original.ReadEvidence)
    assert(original.ReadEvidence.Path ~= source.Path and original.ReadEvidence.Sha256 ~= source.Sha256,
        "Contact read proof cannot be the cue coverage")
    same(observed,cue,{"RunId","Run","Session","HostProcess","HostObservationRef","AnchorTick",
                       "BodyId","DeniedBeginRef","RestoredBeginRef"})
    assert(observed.CueCoverageRef == nil or observed.CueCoverageRef == original.CueCoverageRef,
        "Different contact cue coverage source")
    observed.CueCoverageRef = original.CueCoverageRef
    return observed
end

function bind(ctx,state)
    local record,data = ctx.launch_record,state.data
    assert(not ctx.observe_contact_closure and not ctx.contact_closed_observation,
        "Repeated contact closure registration")
    function ctx.observe_contact_closure()
        local original = assert(ctx.daybreak_contact_original,"Missing original contact session")
        assert(not ctx.contact_closed_observation and original.Owner == record and record == ctx.launch_record and
               original.Scope == ctx.contact_scope_observation and original.Opening and state.opening and state.host,
               "Unbound or repeated contact closure")
        local pending = read(data,original.Closed,path.join(ctx.work_dir,"contact-closed-pending.json"))
        assert(pending.Status == "pending-independent-closure-review" and pending.OriginalDirectory == ctx.work_dir and
               pending.CaptureRef == null and pending.LifetimeReview == null and pending.SharedScopeReview == null,
               "Expected pending original contact collection")
        same(pending.Opening,state.opening,{"Path","Sha256"})
        local first = read(data,state.host)
        local fields = {"RunId","Run","Session","HostProcess","WindowsInstance","QpcDomainRef","VectorSha256",
                        "PlayerA","PlayerB","StartupRef","OwnerReleaseRef","SlotReviewRef"}
        same(pending.Selection,first.Selection,fields)
        same(original.Selection,first.Selection,fields)
        same(pending.Anchor,first.Anchor,{"RunId","Run","Session","HostProcess","AnchorTick","ObservedTick","HostObservationRef"})
        local external = evidence(data,original,pending,ctx.work_dir)
        local projected = inputs.project(data,pending,external)
        local capture = original.Closed.Path.."@"..original.Closed.Sha256
        local participants,scope = lifetime.collect(ctx,data,pending,projected,capture)
        ctx.contact_closed_observation = {Owner=record,Selection=original.Selection,Opening=original.Opening,
            CaptureRef=capture,Inputs=projected,Lifetime=participants,SharedScope=scope}
        record.contactSources = {pending=original.Closed,reads=original.ReadEvidence,cues=original.CueCoverage}
    end
end
