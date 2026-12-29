-- Rust's native diagnostic fixtures are gated by the target at compile time.
function capabilities()
    return {windows_diagnostics=false, external_guest_tools=true}
end

function option(key,value)
    return key == "SDKROOT" and type(value) == "string" and path.is_absolute(value) and os.isdir(value)
end
