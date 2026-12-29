-- Public authored ContactDenial data. These functions never authenticate
-- review references, select an encounter, start a role or grant admission.
local bytes=import("core.base.bytes",{anonymous=true})
local json=import("core.base.json",{anonymous=true})
local dir=os.scriptdir()
local pins=import("pin",{rootdir=dir,anonymous=true})
local materialize=import("materialize",{rootdir=path.join(dir,"../plan"),anonymous=true})
local ids=import("identity",{rootdir=path.join(dir,"../session"),anonymous=true})

local function digest(raw) return hash.sha256(bytes.new(raw)):upper() end
local function text(x) return type(x)=="string" and x:match("%S")~=nil end
local function exact(n) return type(n)=="number" and n>0 and n%1==0 and n<=9007199254740991 end
local function positive(n) return exact(n) or ids.wide(n) end
local function snapshot(record)
    local copy={}
    for k,v in pairs(record) do copy[k]=v end
    return copy
end
local function instance(n)
    if exact(n) then return true end
    local raw=type(n)=="table" and n[false]
    return type(raw)=="string" and raw:match("^[1-9]%d*$") and
        (#raw<20 or (#raw==20 and raw<="18446744073709551615"))
end

function vector()
    local file=path.join(dir,"vector.json")
    assert(os.isfile(file) and not os.islink(file),"missing or linked contact vector")
    local raw=io.readfile(file,{encoding="binary"}):gsub("\r\n","\n")
    assert(digest(raw)==pins.vector(),"contact vector changed")
    local v=json.decode(raw)
    assert(v.originalSha256=="2C32DB2D3B2A470E2C0C2B80F50B1FE94730DC5F424DB4ECC7E69ADF902A6C10"
        and v.tickRateHz==60 and v.minimumLead==300 and v.lead==6,"unreviewed contact timing")
    return v
end

function script(v,anchor)
    local blocks={}
    for i,row in ipairs(v.blocks) do blocks[i]={Tick=row[1],Action=row[2],Count=row[3]} end
    return materialize.script(blocks,anchor)
end

-- For the standalone caller require the original Host observation as well
-- as the independent selection. Full/AddonDenial is a different exercise.
function scenario(sel,anchor)
    local v=vector()
    if type(sel)~="table" or type(anchor)~="table" or sel.Mode~="ContactDenial" or
        sel.Addon~="movement-rust" or not text(sel.RunId) or sel.RunId~=anchor.RunId or
        sel.VectorSha256~=v.originalSha256 then return nil,"explicitly reviewed original" end
    for _,key in ipairs({"StartupRef","OwnerReleaseRef","SlotReviewRef","QpcDomainRef"}) do
        if not text(sel[key]) then return nil,key end
    end
    for _,key in ipairs({"Run","Session","HostProcess","PlayerA","PlayerB"}) do
        if not positive(sel[key]) then return nil,key end
    end
    if sel.PlayerA==sel.PlayerB or not instance(sel.WindowsInstance) then return nil,"original instance or slots" end
    if not text(anchor.HostObservationRef) or not exact(anchor.ObservedTick) or not exact(anchor.AnchorTick) or
        anchor.AnchorTick-anchor.ObservedTick<v.minimumLead or anchor.AnchorTick>9007199254740991-110 then
        return nil,"300-tick"
    end
    local t=anchor.AnchorTick
    local raw=script(v,t)
    local a={Participant="A:1",FileName="contact-denial-A.txt",Bytes=raw,Sha256=digest(raw)}
    local plan={RunId=anchor.RunId,HostObservationRef=anchor.HostObservationRef,AnchorTick=t,
        ObservedTick=anchor.ObservedTick,TickRateHz=v.tickRateHz,InputLeadTicks=v.lead,
        FirstOfferTick=t+v.blocks[1][1]-v.lead,FirstAuthorityTick=t+v.physical[1][1],
        FinalAuthorityTick=t+v.physical[#v.physical][2],ClientA=a,
        ClientB={Participant="B:1",FileName=json.purenull,Bytes=json.purenull,Sha256=json.purenull}}
    return {Selection=snapshot(sel),Anchor=snapshot(anchor),Plan=plan,
        ClientA={Participant="A:1",Role="A",Attempt=1,Slot=1,Player=sel.PlayerA,Script=a}}
end

function caller(sel,anchor)
    if type(sel)~="table" or type(anchor)~="table" then return nil,"original Host anchor" end
    for _,key in ipairs({"Run","Session","HostProcess"}) do
        if not positive(anchor[key]) or anchor[key]~=sel[key] then return nil,"anchor identity differs: "..key end
    end
    return scenario(sel,anchor)
end

-- The caller owns the genuine original slot and connected peer observations.
-- This compares their projection only. A baseline or movement cannot release B.
function passive(original,a)
    if type(original)~="table" then return nil,"genuine original A assignment" end
    local sel,plan,client=original.Selection,original.Plan,original.ClientA
    if type(sel)~="table" or sel.Mode~="ContactDenial" or not text(sel.RunId) or not text(sel.SlotReviewRef) or
        type(original.Anchor)~="table" or original.Anchor.RunId~=sel.RunId or type(plan)~="table" or plan.RunId~=sel.RunId or
        type(client)~="table" or client.Slot~=1 or not positive(client.Player) or client.Player~=sel.PlayerA or
        not positive(sel.PlayerB) or sel.PlayerB==client.Player or not positive(sel.HostProcess) or
        type(a)~="table" or a.RunId~=sel.RunId or a.Participant~="A:1" or a.Player~=client.Player or
        a.Slot~=client.Slot or a.SlotReviewRef~=sel.SlotReviewRef or not text(a.SlotWitnessRef) or
        not positive(a.Process) or a.Process==sel.HostProcess then return nil,"genuine original A assignment" end
    if type(plan.ClientA)~="table" or not text(plan.ClientA.Sha256) or a.ScriptSha256~=plan.ClientA.Sha256 then
        return nil,"exact script binding"
    end
    return {Participant="B:1",Role="B",Attempt=1,Slot=2,Player=sel.PlayerB,Script=json.purenull}
end
