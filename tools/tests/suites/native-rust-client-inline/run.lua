-- Keep the compatibility name and pin the physical source and host gate in inventory order.
function run(ctx)
    local rust = import("rust", {rootdir = path.join(ctx.root, "tools/pipeline/domains/backlog"), anonymous = true})
    -- Keep the original 34 rows pinned independently of the six shared Windows selectors.
    return rust.run(ctx, "client-inline", 40,
        "71B48753DD58CA24786E48F85BFCA869CDFE67DA4FDD885AA03146C0F4351D8F",
        {count=6,digest="496E2986E377843BA60239D1FBA824415A5B7FC9DEF7FBB976511307FEF4D833"})
end
