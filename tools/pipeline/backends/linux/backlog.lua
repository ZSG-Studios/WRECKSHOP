-- Rust's native diagnostic fixtures are gated by the target at compile time.
function capabilities()
    return {windows_diagnostics=false, external_guest_tools=true}
end

function option(key,value)
    return false
end
