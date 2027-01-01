-- Inert files under this test's own role directory. Nothing here launches or approves a role.
local pcall = import("lib.lua.pcall",{anonymous=true})

function check(ctx,spec,work,suffix,routing)
    local opts = {rootdir=ctx.root,anonymous=true}
    local data = import("tools.pipeline.core.data",opts)
    local registry = import("tools.pipeline.core.registry",opts)
    local pins = import("tools.pipeline.domains.launch.pins",opts)
    local release = import("tools.pipeline.domains.launch.trial_release",opts)
    local profiles = import("tools.pipeline.domains.launch.trial_profile",opts)
    local dir = path.relative(work,ctx.root):gsub("\\","/") .. "/live"
    local route = assert(routing.route(spec.mode,spec.run,suffix,dir))
    local profile = profiles.capture(ctx.root,route,pins)
    assert(#profile.Files == 30 and profile.ProjectSchema == 3 and profile.FinalOffset == 57
           and profile.Mode == spec.mode and #profile.SupplementalGameplayProfileSha256 == 64,"Incomplete trial profile")
    local required = {["launch/trial_worker.lua"]=true,["launch/worker_lifetimes.lua"]=true,
                      ["gameplay/trial/common.lua"]=true,["gameplay/trial/disk.lua"]=true,
                      ["launch/trial_acceptance.lua"]=true,["gameplay/trial/selected_row.lua"]=true,
                      ["launch/reason.lua"]=true}
    for _,entry in ipairs(profile.Files) do
        local key = entry.Path:match("^tools/pipeline/domains/(.+)$")
        if key then required[key] = nil end
    end
    for missing in pairs(required) do raise("Missing trial profile source %s",missing) end
    local function image(file,value)
        local location = path.join(ctx.root,file)
        os.mkdir(path.directory(location))
        assert(not os.exists(location) and not os.islink(location))
        io.writefile(location,value,{encoding="binary"})
        return pins.file_identity(location)
    end
    local outcome = import("tools.pipeline.domains.launch.outcome",opts)
    local context = {root=ctx.root,launch_record={trialMode=spec.mode}}
    local value = {Schema=3,TickHz=60,ProtocolSha256=string.rep("F",64),TrialProfile=profile}
    local function accepted() return outcome.accepted("live-project-identity",value,data,context) end
    assert(accepted(), "Matching reviewed trial identity rejected")
    local files = profile.Files
    profile.Files = {}
    for i=1,#files do profile.Files[i] = {} end
    assert(not accepted(), "Empty profile records accepted")
    profile.Files = files
    local original = profile.SupplementalGameplayProfileSha256
    profile.SupplementalGameplayProfileSha256 = string.rep("0",64)
    assert(not accepted(), "Unbound trial profile digest accepted")
    profile.SupplementalGameplayProfileSha256 = original
    local normal = image(route.programs.client,spec.normal)
    local mismatch = image(route.mismatchClient,spec.mismatch)
    local before = {Role="client",Features="client,gameplay-trial",Path=route.programs.client,
                    Length=normal.length,Sha256=normal.sha256,ProjectSchema=3}
    local distinct = {Role="incompatible-client",Features="test-incompatible-client,gameplay-trial",
                      Path=route.mismatchClient,Length=mismatch.length,Sha256=mismatch.sha256,ProjectSchema=4}
    local source = {Commit=string.rep("a",40),SourceSha256=string.rep("B",64)}
    local stage = {ProjectIdentity={Schema=3},Programs={before},ArtifactSha256={client=normal.sha256}}
    local document = {Schema=1,Commit=source.Commit,SourceSha256=source.SourceSha256,Feature="gameplay-trial",
                      NormalBefore=before,NormalAfter=registry.copy(before),Mismatch=distinct}
    local function observe(name,change,why)
        local copy = registry.copy(document)
        if change then change(copy) end
        local file = path.join(work,name .. ".json")
        data.write(file,copy)
        local sha = hash.sha256(file):upper()
        local flags = {["trial-mismatch-release"]=file,["trial-mismatch-release-sha256"]=sha}
        local ok, value = pcall(release.verify,{root=ctx.root},flags,route,stage,source)
        if why then
            assert(not ok and tostring(value):find(why,1,true), "Expected independent release refusal " .. name)
        else
            assert(ok and value.TrialMismatchSha256 == mismatch.sha256 and value.TrialMismatchReleaseSha256 == sha,
                   "Missing separately reviewed mismatch identity")
        end
    end
    observe("pair")
    observe("wrong-before",function(row) row.NormalBefore.Length = normal.length+1 end, "Paired normal-client")
    observe("wrong-after",function(row) row.NormalAfter.Sha256 = mismatch.sha256 end, "Paired normal-client")
    observe("duplicate",function(row) row.Mismatch.Sha256 = normal.sha256 end, "duplicates a selected stage artifact")
    observe("wrong-schema",function(row) row.Mismatch.ProjectSchema = 3 end, "separate schema-4")
    observe("changed-image",function(row) row.Mismatch.Length = mismatch.length+1 end, "differs from the reviewed role release")
end
