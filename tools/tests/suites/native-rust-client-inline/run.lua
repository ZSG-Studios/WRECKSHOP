-- Pin id, exact filter, declaration source, physical source hold and host gate in inventory order.
function run(ctx)
    local rust = import("rust", {rootdir = path.join(ctx.root, "tools/pipeline/domains/backlog"), anonymous = true})
    -- Keep the original 34 rows pinned independently of the six shared Windows selectors.
    return rust.run(ctx, "client-inline", 40,
        "5415072FF75331DC43A33BB8AC12ADB99B5DE8B9432A8759B702564CAFDEA8D2",
        {count=6,digest="CC07B562BE4E3A079EE3B4DA072D5007963063EDFA191322B15083B94BDE1A97"})
end
