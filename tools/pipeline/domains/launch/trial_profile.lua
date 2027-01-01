-- This inventory describes the portable producer, never an old collection.
-- Keep the compact ordered profile wire format. A changed input needs its own
-- independent profile review before capture. A computed digest is not approval.
local bytes = import("core.base.bytes",{anonymous=true})
local sources = {
    "gameplay/plan/stock.json","gameplay/plan/materialize.lua","gameplay/plan/pins.json",
    "gameplay/plan/display.json","gameplay/compare/checkpoints.json",
    "launch/stage.lua","launch/session.lua","launch/process.lua","launch/live_roles.lua",
    "launch/status.lua","launch/reason.lua","launch/role_order.lua","launch/trial_routing.lua","launch/trial_profile.lua",
    "launch/trial_release.lua","launch/trial_acceptance.lua","launch/trial_session.lua","launch/trial_baselines.lua",
    "launch/trial_authority.lua","launch/trial_worker.lua","launch/worker_lifetimes.lua",
    "launch/pins.lua","launch/capture.lua","gameplay/trial/common.lua","gameplay/trial/disk.lua",
    "gameplay/session/trace.lua","gameplay/trial/finish.lua",
    "gameplay/session/identity.lua","gameplay/trial/evidence.lua","gameplay/trial/selected_row.lua"
}

function capture(root,route,pins)
    assert((route.mode == "GameplayZero" or route.mode == "GameplayImpaired") and
        route.feature == "gameplay-trial" and route.projectSchema == 3 and route.finalOffset == 57,
        "Unexpected gameplay trial profile")
    local rows, text = {}, {}
    for _,file in ipairs(sources) do
        local name = "tools/pipeline/domains/" .. file
        local item = pins.file_identity(path.join(root,name))
        assert(item.length > 0, "Empty trial profile source")
        table.insert(rows,{Path=name,Length=item.length,Sha256=item.sha256})
        table.insert(text,string.format('{"Path":"%s","Length":%d,"Sha256":"%s"}',name,item.length,item.sha256))
    end
    local document = string.format('{"Mode":"%s","Feature":"gameplay-trial","ProjectSchema":3,"FinalOffset":57,"Files":[%s]}',
        route.mode,table.concat(text,","))
    return {Mode=route.mode,Feature=route.feature,ProjectSchema=route.projectSchema,FinalOffset=route.finalOffset,
        Files=rows,SupplementalGameplayProfileSha256=hash.sha256(bytes(document)):upper()}
end


function matches(root,profile,mode,data,pins)
    if not data.is_object(profile) or profile.Mode ~= mode or
        (mode ~= "GameplayZero" and mode ~= "GameplayImpaired") or
        profile.Feature ~= "gameplay-trial" or profile.ProjectSchema ~= 3 or profile.FinalOffset ~= 57 or
        not data.is_array(profile.Files) or #profile.Files ~= #sources then return false end
    local current = capture(root,{mode=mode,feature="gameplay-trial",projectSchema=3,finalOffset=57},pins)
    if profile.SupplementalGameplayProfileSha256 ~= current.SupplementalGameplayProfileSha256 then return false end
    for index, expected in ipairs(current.Files) do
        local row = profile.Files[index]
        if not data.is_object(row) or row.Path ~= expected.Path or row.Sha256 ~= expected.Sha256
            or row.Length ~= expected.Length then return false end
    end
    return true
end
