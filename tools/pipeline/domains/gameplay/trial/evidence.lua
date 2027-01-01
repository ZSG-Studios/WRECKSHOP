-- A launcher's session id is a signed 64-bit DateTime.Ticks value. LuaJIT
-- numbers are doubles. Keep wide ids interned for exact identity joins, and
-- preserve all non-integral JSON tokens without ever treating one as a tick.
local function number(p,raw)
    if raw:match("^%-?%d+$") and not raw:match("^%-?0%d") then
        local digits=raw:sub(1,1)=="-" and raw:sub(2) or raw
        if #digits<16 or (#digits==16 and digits<="9007199254740991") then return tonumber(raw) end
    else
        local mantissa=raw:gsub("[eE][%+%-]?%d+$","")
        assert(not mantissa:match("^%-?0%d") and
            (mantissa:match("^%-?%d+$") or mantissa:match("^%-?%d+%.%d+$")),"invalid JSON number")
    end
    local atom=p.interned[raw]
    if not atom then
        -- A JSON object cannot supply this key. Structural comparisons must
        -- distinguish numeric atoms from each other and from empty objects.
        atom={[false]=raw}
        p.interned[raw],p.lexemes[atom]=atom,raw
    end
    return atom
end

function init(p)
    p.lexemes,p.interned={},{}
    local h=p.common
    local function capture_id(v)
        local raw=p.lexemes[v]
        if not raw then return h.integer(v) end
        return p.interned[raw]==v and raw:match("^[1-9]%d*$")~=nil and
            (#raw<19 or (#raw==19 and raw<="9223372036854775807"))
    end
    p.common=h.clone(h,{
        capture_id=capture_id,
        integer=function(v,minimum)
            if not p.lexemes[v] then return h.integer(v,minimum) end
            return capture_id(v)
        end,
        decimal=function(v) return p.lexemes[v] or h.decimal(v) end,
        identifier=function(s)
            if not s then return nil end
            assert(s:match("^[1-9]%d*$"),"invalid public id")
            local v=number(p,s)
            assert(capture_id(v),"public id outside signed 64-bit range")
            return v
        end
    })
end

local function utf8_text(raw)
    local i=1
    while true do
        i=raw:find("[\128-\255]",i)
        if not i then return end
        local b,c=raw:byte(i,i+1)
        local n=b<224 and 1 or b<240 and 2 or 3
        assert(b>=194 and b<=244 and i+n<=#raw and
            (b~=224 or c>=160) and (b~=237 or c<=159) and
            (b~=240 or c>=144) and (b~=244 or c<=143),"invalid UTF-8 scalar")
        for k=i+1,i+n do
            local v=raw:byte(k)
            assert(v>=128 and v<=191,"invalid UTF-8 continuation")
        end
        i=i+n+1
    end
end

function row(p,text)
    local pos=1
    local function peek()
        pos=text:find("[^ \r\n\t]",pos) or #text+1
        return text:sub(pos,pos)
    end
    local function quoted()
        assert(peek()=='"',"expected a JSON string")
        local start=pos
        pos=pos+1
        local escaped=false
        while pos<=#text do
            pos=assert(text:find('[%z\1-\31\\"]',pos),"unterminated JSON string")
            local token=text:sub(pos,pos)
            if token=='"' then
                pos=pos+1
                if not escaped then return text:sub(start+1,pos-2) end
                local decoded=p.data.decode(text:sub(start,pos-1),"escaped trial value")
                utf8_text(decoded)
                return decoded
            end
            assert(token=="\\","control byte in JSON string")
            escaped=true
            pos=pos+2
        end
        raise("unterminated JSON string")
    end
    local function value(depth)
        assert(depth<=64,"trial JSON nesting exceeds 64")
        local token=peek()
        if token=='"' then return quoted() end
        if token=="{" or token=="[" then
            local object=token=="{"
            local close=object and "}" or "]"
            local result,keys=object and {} or p.data.array(),{}
            pos=pos+1
            if peek()==close then pos=pos+1 return result end
            while true do
                local key=#result+1
                if object then
                    key=quoted()
                    assert(not keys[key:lower()],"duplicate or case-aliased trial key "..key)
                    keys[key:lower()]=true
                    assert(peek()==":","missing trial JSON field delimiter")
                    pos=pos+1
                end
                result[key]=value(depth+1)
                local separator=peek()
                pos=pos+1
                if separator==close then return result end
                assert(separator==",","missing trial JSON separator")
            end
        end
        local start=pos
        pos=text:find("[ \r\n\t,}%]]",pos) or #text+1
        local raw=text:sub(start,pos-1)
        if raw=="null" then return p.json.purenull end
        if raw=="true" then return true end
        if raw=="false" then return false end
        return number(p,raw)
    end
    assert(p.general or peek()=="{","expected a trial JSON object")
    local obj=value(0)
    assert(peek()=="","trailing data in trial JSON")
    return obj
end

local function quote(s)
    return '"'..s:gsub('[%z\1-\31\\"]',function(c)
        if c=='"' or c=="\\" then return "\\"..c end
        return string.format("\\u%04X",c:byte())
    end)..'"'
end

-- Sorted object keys give shape comparison identical semantics for maps,
-- while arrays, nulls, opaque integer tokens and strings remain distinct.
function encode(p,v)
    if v==p.json.purenull then return "null" end
    if p.lexemes[v] then return p.lexemes[v] end
    if type(v)=="string" then return quote(v) end
    if type(v)=="number" then return v==0 and "0" or string.format("%.0f",v) end
    if type(v)=="boolean" then return tostring(v) end
    assert(type(v)=="table","cannot serialize missing trial evidence")
    local fields={}
    if p.data.is_array(v) then
        for i,row in ipairs(v) do fields[i]=encode(p,row) end
        return "["..table.concat(fields,",").."]"
    end
    for key,row in pairs(v) do table.insert(fields,quote(key)..":"..encode(p,row)) end
    table.sort(fields)
    return "{"..table.concat(fields,",").."}"
end

function digest(p,raw)
    return hash.sha256(p.bytes.new(raw)):upper()
end

function pin(p,ref,label,leaf)
    assert(p.data.is_object(ref) and type(ref.Path)=="string" and not ref.Path:find("%z")
        and not ref.Path:find("$(",1,true) and path.is_absolute(ref.Path)
        and type(ref.Sha256)=="string" and #ref.Sha256==64 and ref.Sha256:match("^[0-9A-F]+$") and
        (not leaf or path.filename(ref.Path)==leaf) and os.isfile(ref.Path) and not os.islink(ref.Path),
        "missing original or independent SHA-256 for "..label)
    local dir=path.directory(path.absolute(ref.Path))
    while dir do
        local parent = path.directory(dir)
        local checked = dir:match("^%a:$") and dir .. "/" or dir
        if parent == dir and checked == dir then break end
        assert(not os.islink(checked),"linked original directory for "..label)
        if checked ~= dir or not parent or parent == "" then break end
        dir = parent
    end
    assert(hash.sha256(ref.Path):upper()==ref.Sha256,"wrong digest for "..label)
    table.insert(p.pins,ref)
end

function original(p,ref)
    local raw=io.readfile(ref.Path,{encoding="binary"})
    assert(#raw>0 and digest(p,raw)==ref.Sha256,"changed or empty trial source "..ref.Path)
    utf8_text(raw)
    return raw
end

function document(p,ref)
    local raw=original(p,ref)
    return row(p,(raw:gsub("^\239\187\191","")))
end

function lines(p,ref,role)
    local raw=original(p,ref)
    -- The original journal must be closed before normalizing line endings.
    if role=="Authority" or role=="Worker" then
        assert(raw:byte(-1)==10,"incomplete "..role:lower().." log line")
    end
    local rows=p.data.array()
    local text=raw:gsub("^\239\187\191",""):gsub("\r\n","\n"):gsub("\r","\n")
    if text:byte(-1)~=10 then text=text.."\n" end
    for line in text:gmatch("([^\n]*)\n") do
        table.insert(rows,(role=="A" or role=="B") and line or row(p,line))
    end
    assert(#rows>0,"empty trial source "..role)
    return rows,raw
end

function write(p,dir,key,value)
    local file=path.join(dir,key..".json")
    assert(not os.exists(file) and not os.islink(file),"preserving existing trial evidence "..key)
    local raw=encode(p,value)
    io.writefile(file,raw,{encoding="binary"})
    assert(hash.sha256(file):upper()==digest(p,raw),"trial write failed "..key)
    return {Path=file,Sha256=digest(p,raw)}
end
