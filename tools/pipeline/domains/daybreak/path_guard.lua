-- Check every original ancestor, including the actual filesystem root.
-- Identity comparison/hashing stays with callers; this does not canonicalize inputs.
local function key(p) return (p:gsub("\\","/")) end
local function root(p)
    if p=="/" or p:match("^%a:/$") then return true end
    local server,share=p:match("^//([^/]+)/([^/]+)/?$")
    return server~=nil and server~="?" and server~="." and share~="." and share~=".."
end
function check(file,reason)
    assert(type(file)=="string" and file~="" and not file:find("%z"),reason)
    local current=file
    local seen={}
    while true do
        -- Xmake's native dirname may represent the drive root as D:.
        -- Inspect D:/ itself, never the drive-relative current directory D:.
        if current:match("^%a:$") then current=current.."/" end
        local here=key(current)
        assert((path.is_absolute(current) or root(here)) and not seen[here],reason)
        seen[here]=true
        assert(not os.islink(current),reason)
        if root(here) then return true end
        local parent=path.directory(current)
        assert(type(parent)=="string" and parent~="",reason)
        if parent:match("^%a:$") then parent=parent.."/" end
        local above=key(parent)
        local prefix=above:sub(-1)=="/" and above or above.."/"
        assert(#above<#here and here:sub(1,#prefix)==prefix,reason)
        current=parent
    end
end