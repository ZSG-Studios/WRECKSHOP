-- Same request -> extraction -> readback join used at the ordinary clean-stop boundary.
-- Pixel interpretation and strict PF1 review remain independent; this module cannot grant either verdict.
local pcall=import("lib.lua.pcall",{anonymous=true})
function observe(record,fields,core)
    assert(type(record.stdout)=="string" and path.is_absolute(record.stdout),"original rendering log path missing")
    if not os.isfile(record.stdout) then return end
    local ancestor=record.stdout
    while ancestor~=path.directory(ancestor) do assert(not os.islink(ancestor),"redirected original rendering log");ancestor=path.directory(ancestor) end
    assert(not os.islink(record.stdout) and os.filesize(record.stdout)<=67108864,"original rendering log redirected or oversized")
    local raw=io.readfile(record.stdout,{encoding="binary"})
    local tail=raw:match("([^\n]*)$") or ""
    assert(#tail<=65536,"oversized incomplete original rendering line")
    local requests,extractions,readbacks={}, {},{}
    local ordinary={blank=true,movement=true,contact=true}
    local n=0
    for line in raw:gmatch("([^\n]*)\n") do
        n=n+1;line=line:gsub("\r$","");assert(#line<=65536,"oversized original rendering line")
        local name=line:match("^([a-z_]+) ")
        if name=="client_frame_readback_request" or name=="client_render_extraction" or name=="client_frame_readback" then
            local row=fields(line);row.line=n;row.originalRaw=line
            -- PF1 has its own additional readback vocabulary and independent reader.
            if name=="client_render_extraction" or ordinary[row.kind] then
                assert(row.bevy_frame and row.bevy_frame:match("^%d+$"),"invalid original rendered frame")
                local map=name=="client_frame_readback_request" and requests or name=="client_render_extraction" and extractions or readbacks
                local key=name=="client_frame_readback" and row.kind or row.bevy_frame
                if map[key] then map[key].duplicate=true else map[key]=row end
            end
        end
    end
    local kind=record.role=="Blank" and "blank" or "movement"
    local r=readbacks[kind];if not r then return end
    local x=extractions[r.bevy_frame];local q=requests[r.bevy_frame]
    assert(not r.duplicate and x and not x.duplicate and q and not q.duplicate and
        q.kind==r.kind and q.screen==r.screen and q.attempt and q.attempt:match("^[1-3]$") and
        q.line<x.line and x.line<r.line,"readback lacks unique original request/extraction")
    local screen=kind=="blank" and "Blank" or "Movement"
    assert(r.screen==screen and x.screen==screen and x.confirmed_tick==r.confirmed_tick and x.cue_id==r.cue_id and
        x.ui_mode=="true" and x.ui_controls=="true" and x.visible_floor=="true","original scene/readback disagree")
    assert(r.width and r.width:match("^[1-9]%d*$") and r.height and r.height:match("^[1-9]%d*$") and
        #r.width<=10 and #r.height<=10 and tonumber(r.width)<=4294967295 and tonumber(r.height)<=4294967295 and
        x.viewport==("Some(["..r.width..", "..r.height.."])"),"original camera extent differs")
    local function vector(value,size)
        local body=value and value:match("^Some%((%[.*%])%)$")
        assert(body,"original camera vector absent")
        local v=core.decode(body,"original camera vector")
        assert(core.is_array(v) and #v==size,"original camera vector size differs")
        for _,a in ipairs(v) do assert(type(a)=="number" and a==a and a~=math.huge and a~=-math.huge,"nonfinite camera vector") end
        return v
    end
    vector(x.camera_m,3);local quaternion=vector(x.camera_xyzw,4)
    assert(quaternion[1]~=0 or quaternion[2]~=0 or quaternion[3]~=0 or quaternion[4]~=0,"zero original camera quaternion")
    if kind=="blank" then
        assert(x.epoch=="None" and r.confirmed_tick=="None" and x.owner=="None" and r.cue_id=="None" and
            x.visible_body_m=="None" and x.visible_sensor_cue=="false","blank scene contains movement state")
    else
        assert(x.epoch and x.epoch:match("^Some%(%d+%)$") and r.confirmed_tick and r.confirmed_tick:match("^Some%(%d+%)$") and
            x.ui_tick=="true" and x.ui_owner=="true","movement scene lacks original confirmed HUD")
        vector(x.visible_body_m,3)
    end
    local supplied=core.decode(r.path,"original readback filename")
    assert(type(supplied)=="string","original readback path is not data")
    if supplied:sub(1,4)=="\\\\?\\" then supplied=supplied:sub(5) end
    assert(path.is_absolute(supplied),"original readback path is not absolute")
    assert(type(record.frames)=="string" and path.is_absolute(record.frames),"original frame directory missing")
    local file=path.join(record.frames,kind..".png")
    local observed,expected=path.absolute(supplied),path.absolute(file)
    if os.host()=="windows" then observed=observed:lower();expected=expected:lower() end
    assert(observed==expected and os.isfile(file) and not os.islink(file),"original PNG path differs")
    local current=file
    while current~=path.directory(current) do assert(not os.islink(current),"redirected original PNG");current=path.directory(current) end
    local image=assert(io.open(file,"rb"))
    local read,head=pcall(image.read,image,24)
    local close,closed=pcall(image.close,image)
    assert(read and close and closed==true and type(head)=="string" and #head==24 and
        head:sub(1,8)=="\137PNG\r\n\26\n" and head:sub(13,16)=="IHDR","original PNG header incomplete")
    local function u32(offset) local a,b,c,d=head:byte(offset,offset+3);return ((a*256+b)*256+c)*256+d end
    assert(u32(17)==tonumber(r.width) and u32(21)==tonumber(r.height),"original PNG dimensions differ")
    return {name=kind..".png",sha256=hash.sha256(file):upper(),frame=r.bevy_frame,requestLine=q.line,
        extractionLine=x.line,readbackLine=r.line,tick=r.confirmed_tick,epoch=x.epoch,process=record.identity,
        originalRef=record.stdout..":"..r.line,originalRaw=r.originalRaw,
        requestRef=record.stdout..":"..q.line,requestRaw=q.originalRaw,
        extractionRef=record.stdout..":"..x.line,extractionRaw=x.originalRaw,
        status="original-readback-retained; independent-pixel-and-PF1-review-pending"}
end