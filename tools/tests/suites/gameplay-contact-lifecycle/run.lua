function run(ctx)
    local runner = import("coordinator", {rootdir = path.join(ctx.root, "tools/pipeline/domains/gameplay"), anonymous = true})
    return runner.run(ctx, "gameplay-contact-lifecycle", "contact", 147, {
        ["scenario-shared-scope-run-id-array"] = "cases/scenario-shared-scope-run-id-array.json",
        ["scenario-lifetime-capture-reference-array"] = "cases/scenario-lifetime-capture-reference-array.json",
        ["scenario-shared-lifetime-review-reference-array"] = "cases/scenario-shared-lifetime-review-reference-array.json",
        ["scenario-shared-launcher-reference-array"] = "cases/scenario-shared-launcher-reference-array.json",
        ["scenario-shared-b-capture-reference-array"] = "cases/scenario-shared-b-capture-reference-array.json",
        ["scenario-original-a-stream-reference-array"] = "cases/scenario-original-a-stream-reference-array.json"
    })
end
