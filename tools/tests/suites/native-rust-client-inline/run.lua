-- Keep the compatibility name and pin the physical source and host gate in inventory order.
function run(ctx)
    local rust = import("rust", {rootdir = path.join(ctx.root, "tools/pipeline/domains/backlog"), anonymous = true})
    -- Keep the original 34 rows pinned independently of the later client selectors.
    return rust.run(ctx, "client-inline", 79,
        "71B48753DD58CA24786E48F85BFCA869CDFE67DA4FDD885AA03146C0F4351D8F",
        {count=45,digest="882403B8E88ACFB8D4554DC14A91A0D3A011A2F9F80F3D4E4D85DB02F189B2A7"})
end
