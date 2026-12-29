-- Rust's native diagnostic fixtures are gated by the target at compile time.
function capabilities()
    return {windows_diagnostics=true, external_guest_tools=false}
end

function option(key,value)
    return key == "Git" and type(value) == "string" and path.is_absolute(value)
end
