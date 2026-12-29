-- Exercise the same declaration reader used by layout/rust-test-inventory.
function check(f, spec)
    local reader = import("domains.verification.layout_rust",
        {rootdir = path.join(f.ctx.root, "tools", "pipeline"), anonymous = true})
    local source = {module = spec.module, file = "timing.rs", panic = spec.panic, modules = {"tests"}}
    local function read(lines)
        return reader.declarations("mod tests {\n" .. table.concat(lines, "\n") .. "\n}\n", source)
    end
    local baseline, problem = read(spec.baseline)
    if not baseline then raise(problem) end
    f.fixtures.equal_list(baseline, spec.expected, "Rust test inventory")
    if spec.changed then
        local changed, reason = read(spec.changed)
        local expected = spec.module .. " contains an ignored or unrecognized test declaration in timing.rs."
        if spec.panic then expected = spec.module .. " expects the panic annotation only on " .. spec.panic .. "." end
        if changed ~= nil or reason ~= expected then raise("Wrong Rust declaration verdict: " .. tostring(reason)) end
    elseif spec.id ~= "rust-expected-panic" then
        raise("Missing negative Rust fixture")
    end
end
