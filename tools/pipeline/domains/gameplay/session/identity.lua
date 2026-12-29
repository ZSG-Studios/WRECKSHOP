-- Lossless live JSON codec. A JSON object cannot have a boolean key.
-- A wide integer and a JSON string of the same digits must never compare equal.
function wide(v)
    if type(v)~="table" then return false end
    local raw=v[false]
    return type(raw)=="string" and raw:match("^[1-9]%d*$")~=nil and
        (#raw<19 or (#raw==19 and raw<="9223372036854775807"))
end

function decimal(v)
    if wide(v) then return v[false] end
    assert(type(v)=="number" and v>=0 and v%1==0 and v<=9007199254740991,"invalid public decimal identifier")
    return string.format("%.0f",v)
end

function publication(peer,epoch,tick)
    return decimal(peer).."/"..decimal(epoch).."/"..decimal(tick)
end

function codec(dir,core)
    local reader=import("trial.evidence",{rootdir=dir,anonymous=true})
    local p={json=import("core.base.json",{anonymous=true}),data=core,lexemes={},interned={},general=true}
    local data={array=core.array}
    data.is_object=function(v) return core.is_object(v) and not p.lexemes[v] end
    data.is_array=function(v) return core.is_array(v) and not p.lexemes[v] end
    data.decode=function(raw,label)
        assert(type(raw)=="string" and #raw>0,label or "empty JSON")
        return reader.row(p,raw)
    end
    data.read=function(file)
        assert(os.isfile(file) and not os.islink(file),"missing ordinary JSON document")
        return data.decode(io.readfile(file,{encoding="binary"}),file)
    end
    data.write=function(file,v)
        assert(not os.exists(file) and not os.islink(file),"preserving previous observation")
        local raw=reader.encode(p,v).."\n"
        io.writefile(file,raw,{encoding="binary"})
        assert(io.readfile(file,{encoding="binary"})==raw,"observation write differs")
    end
    return data
end
