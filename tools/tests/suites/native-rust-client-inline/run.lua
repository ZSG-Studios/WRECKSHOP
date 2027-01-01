-- Keep the compatibility name and pin the physical source and host gate in inventory order.
function run(ctx)
    local rust = import("rust", {rootdir = path.join(ctx.root, "tools/pipeline/domains/backlog"), anonymous = true})
    -- Keep the original 34 rows pinned independently of the later client selectors.
    return rust.run(ctx, "client-inline", 77,
        "71B48753DD58CA24786E48F85BFCA869CDFE67DA4FDD885AA03146C0F4351D8F",
        {count=43,digest="AD7EB09620C80FDD7829E9F66384A6B8EE9E5921CCBDA6640BF28B6DBD433ECB"})
end
