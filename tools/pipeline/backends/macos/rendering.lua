-- The selected binary is inside Blender.app/Contents/MacOS.
function foundry_python(blender)
    local contents = path.directory(path.directory(blender))
    return path.join(contents, "Resources", "5.3", "python", "bin"), "^python3%.%d+$"
end
