-- Offline: live-normalize carries the contact image report into its published
-- result. The real route and image reader run in a private root. The physical
-- join and both independent reviews are stubs, so this proves none of them.
local requested="client_frame_readback_request kind=contact attempt=1 screen=Movement bevy_frame=125\n"
local written="client_frame_readback kind=contact screen=Movement bevy_frame=125 path=contact.png\n"
local scope='Scope="windows-live-contact-denial",RunId="unit-run",SessionId=data.decode("7")'

local stubs={
    ["gameplay/contact/normalize.lua"]=[[
function run(ctx,flags,directory,src,data,dir)
    local reader=import("tools.pipeline.domains.gameplay.contact.normalize",{rootdir=ctx.unit.root,anonymous=true})
    return {Mode="ContactDenial",GuestVerdict="Missing-Daybreak",Physical={GuestVerdict="Missing-Daybreak"},]]..scope..[[,
        Sources={Unit="stub"},ContactImages=reader.images(data,ctx.unit.record,ctx.unit.logs)}
end
]],
    ["gameplay/contact/review.lua"]=[[
function verify(ctx,request,contact,directory,src,data,dir)
    return {Result="pass",]]..scope..[[,EvidenceSha256=string.rep("B",64)}
end
]],
    ["daybreak/contact_review.lua"]=[[
function verify(ctx,review,contact,directory,src,data,dir)
    return {Result="pass",]]..scope..[[,EvidenceSha256=string.rep("C",64)}
end
]]}

function check(ctx)
    local opt={rootdir=ctx.root,anonymous=true}
    local data=import("tools.pipeline.core.data",opt)
    local route=import("tools.pipeline.domains.gameplay.live",opt)
    local root=path.join(ctx.root,".data/tmp/contact-result-"..hash.uuid4():gsub("-",""))
    for _,file in ipairs({"core/data.lua","domains/gameplay/session/identity.lua",
                          "domains/gameplay/session/sources.lua","domains/gameplay/trial/evidence.lua"}) do
        local copy=path.join(root,"tools/pipeline",file)
        os.mkdir(path.directory(copy))
        os.cp(path.join(ctx.root,"tools/pipeline",file),copy)
    end
    for file,text in pairs(stubs) do
        local stub=path.join(root,"tools/pipeline/domains",file)
        os.mkdir(path.directory(stub))
        io.writefile(stub,text,{encoding="binary"})
    end
    local request=path.join(root,"review.json")
    io.writefile(request,'{"RunId":"unit-run","SessionId":7,"ReadReview":{"Path":"unit"}}\n',{encoding="binary"})

    for _,case in ipairs({
        {name="complete",record={A="seen",B="seen"},b=requested..written,requested=true,present=true,unproved=""},
        {name="unrequested",record={A="seen",B="missing"},b="unit\n",requested=false,present=false,
            unproved="WS-146 WS-098"}
    }) do
        local work=path.join(root,case.name)
        os.mkdir(work)
        local done=route.run({root=root,work_dir=work,command="live-normalize",launch_record={},
            cancelled=function() return false end,
            unit={root=ctx.root,record=case.record,logs={A=requested..written,B=case.b}}},
            {["review-input"]=request,["review-input-sha256"]=hash.sha256(request)},"collection")
        assert(done.result=="pass" and done.evidence==path.join(work,"live-normalize.json"),"contact result was not published")
        -- The first file is the public original, the second the reviewed result.
        for _,leaf in ipairs({"contact-observations.json","live-normalize.json"}) do
            local images=data.read(path.join(work,leaf)).ContactImages
            assert(data.is_object(images),leaf.." does not report the contact images")
            assert(images.A.Requested==true and images.A.Present==true and images.B.Requested==case.requested and
                images.B.Present==case.present and images.Basis=="client-log-only" and data.is_array(images.NotProved) and
                table.concat(images.NotProved," ")==case.unproved,leaf.." changed the contact image report")
        end
    end
    os.rm(root)
    return true
end
