-- Blender's self-contained Linux distribution uses a versioned interpreter.
function foundry_python(blender)
    return path.join(path.directory(blender), "5.3", "python", "bin"), "^python3%.%d+$"
end
