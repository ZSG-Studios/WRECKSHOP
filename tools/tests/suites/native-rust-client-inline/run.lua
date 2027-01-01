-- Keep the compatibility name and pin the physical source and host gate in inventory order.
function run(ctx)
    local rust = import("rust", {rootdir = path.join(ctx.root, "tools/pipeline/domains/backlog"), anonymous = true})
    -- Keep the original 34 rows pinned independently of the later client selectors.
    return rust.run(ctx, "client-inline", 65,
        "71B48753DD58CA24786E48F85BFCA869CDFE67DA4FDD885AA03146C0F4351D8F",
        {count=31,digest="5F14EA0C75E25E74A27CA1B4A78BC32327A29E90945A15E3B1D440D9A63A0C4E"})
end
