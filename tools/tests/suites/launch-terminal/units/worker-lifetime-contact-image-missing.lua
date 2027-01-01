-- Offline: a missing contact image is reported and leaves WS-146 and WS-098
-- unproved. It is not a refusal.
local requested="client_frame_readback_request kind=contact attempt=1 screen=Movement bevy_frame=125\n"
local written="client_frame_readback kind=contact screen=Movement bevy_frame=125 path=contact.png\n"

function check(ctx)
    local opt={rootdir=ctx.root,anonymous=true}
    local data=import("tools.pipeline.core.data",opt)
    local reader=import("tools.pipeline.domains.gameplay.contact.normalize",opt)
    local other="client_frame_readback_request kind=movement attempt=1 screen=Movement bevy_frame=99\n"
    -- Never requested, then requested but never written.
    for _,case in ipairs({{log=other,requested=false},{log=other..requested,requested=true}}) do
        for _,role in ipairs({"A","B"}) do
            local present=role=="A" and "B" or "A"
            local images=reader.images(data,{[role]="missing",[present]="seen"},
                {[role]=case.log,[present]=requested..written})
            assert(images[role].Requested==case.requested and images[role].Present==false and
                images[present].Requested==true and images[present].Present==true,"wrong contact image state")
            assert(data.is_array(images.NotProved) and table.concat(images.NotProved," ")=="WS-146 WS-098",
                "missing contact image did not leave WS-146 and WS-098 unproved")
        end
    end
    return true
end
