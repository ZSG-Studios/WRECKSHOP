-- Offline: the contact reader reports a complete image set, and refuses an
-- absent, malformed or contradictory launcher record by its exact reason.
local pcall=import("lib.lua.pcall",{anonymous=true})
local requested="client_frame_readback_request kind=contact attempt=1 screen=Movement bevy_frame=125\n"
local written="client_frame_readback kind=contact screen=Movement bevy_frame=125 path=contact.png\n"

function check(ctx)
    local opt={rootdir=ctx.root,anonymous=true}
    local data=import("tools.pipeline.core.data",opt)
    local reader=import("tools.pipeline.domains.gameplay.contact.normalize",opt)
    local function read(raw,log)
        return reader.images(data,raw and data.decode(raw,"unit record"),{A=log or requested..written,B=requested..written})
    end
    -- The launcher stops waiting after 5 s. An image written later still counts.
    for _,raw in ipairs({'{"A":"seen","B":"seen"}','{"A":"missing","B":"seen"}'}) do
        local images=read(raw)
        for _,role in ipairs({"A","B"}) do
            assert(images[role].Requested==true and images[role].Present==true,"complete contact image was not reported")
        end
        assert(#images.NotProved==0 and images.Basis=="client-log-only","complete contact images were misreported")
    end
    for _,case in ipairs({
        {nil,"missing launcher record daybreakContactImages"},
        {"null","missing launcher record daybreakContactImages"},
        {"[]","malformed daybreakContactImages: expected an object"},
        {'"seen"',"malformed daybreakContactImages: expected an object"},
        {'{"A":"seen"}',"malformed daybreakContactImages: missing client B"},
        {'{"A":"seen","B":true}',"malformed daybreakContactImages: unknown state for client B"},
        {'{"A":"seen","B":"seen","Host":"seen"}',"malformed daybreakContactImages: unexpected field"},
        {'{"A":"seen","B":"seen"}',"recorded contact image of client A is absent from its log",requested},
        -- The final line has no end, so the image was not completely reported.
        {'{"A":"seen","B":"seen"}',"recorded contact image of client A is absent from its log",requested..written:sub(1,-2)},
        {'{"A":"seen","B":"seen"}',"contact image of client A was written without a request",written}
    }) do
        local ok,problem=pcall(read,case[1],case[3])
        assert(not ok and tostring(problem):find(case[2],1,true),"expected ["..case[2].."], observed ["..tostring(problem).."]")
    end
    return true
end
