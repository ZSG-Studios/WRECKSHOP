-- Bundled interpreter in the regular Blender 5.3 Windows installation.
function foundry_python(blender)
    return path.join(path.directory(blender), "5.3", "python", "bin"), "^python%.exe$"
end
