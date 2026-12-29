-- Platform-specific naming and supported native build inputs.
function tool_input(key)
    return key=="Linker" or key=="LinkerSha256"
end

function same_folder(a,b)
    return a==b
end
