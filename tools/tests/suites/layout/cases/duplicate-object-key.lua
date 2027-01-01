-- Receipt readers rely on data.decode to refuse a repeated name, which would
-- otherwise let the last digest silently win.
function check(ctx)
    local data = import("data", {rootdir = path.join(ctx.root, "tools", "pipeline", "core"), anonymous = true})
    local accepted = data.decode('{"glb":"first","blend":"second"}', "receipt")
    assert(accepted.glb == "first" and accepted.blend == "second", "A valid object was misread")
    -- The second spelling escapes one letter of the same name.
    for _, text in ipairs({'{"glb":"first","glb":"second"}', '{"glb":"first","\\u0067lb":"second"}'}) do
        local refusal
        try {
            function () data.decode(text, "receipt") end,
            catch { function (err) refusal = tostring(err) end }
        }
        assert(refusal and refusal:find("receipt: duplicate object key", 1, true),
            "Expected a duplicate object key refusal, got " .. tostring(refusal))
    end
    return true
end
