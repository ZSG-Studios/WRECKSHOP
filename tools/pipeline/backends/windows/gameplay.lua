-- Platform-specific naming and supported native build inputs.
function tool_input(key)
    return key=="Git"
end

function same_folder(a,b)
    return a:lower()==b:lower()
end
