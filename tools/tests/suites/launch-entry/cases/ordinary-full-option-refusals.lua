-- The explicit ordinary Full fixture option: every refusal happens before a launch.
function check(ctx,row,spec)
    assert(row.id=="ordinary-full-option-refusals" and spec.id==row.id and spec.kind==row.id,
        "wrong ordinary Full option case")
    local opt={rootdir=ctx.root,anonymous=true}
    local options=import("tools.pipeline.core.command_options",opt)
    local full=import("tools.pipeline.domains.daybreak.full",opt)
    local pcall=import("lib.lua.pcall",{anonymous=true})
    local name,digest="ordinary-full-fixture-sha256",spec.digest

    local function refused(message,action,...)
        local ok,reason=pcall(action,...)
        assert(not ok and tostring(reason):find(message,1,true),"expected refusal: "..message)
    end
    local function flags(mode,value)
        return {["connection-hooks"]="hooks.lua",["pins-file"]="pins.json",mode=mode,[name]=value}
    end
    local function live(command,selected) return options.check_live(command,selected,"scenario.json") end

    -- Valid and omitted on the existing route.
    live("live-session",flags("Full",digest))
    live("live-session",flags("Full"))
    live("live-session",flags("EarlyMovement"))
    live("live-session",flags())
    options.unique({"live-session","--"..name.."="..digest,"--mode=Full"})
    local forwarded=table.concat(options.argv(flags("Full",digest:lower()),"scenario.json"),"\n")
    assert(forwarded:find("--"..name.."="..digest,1,true),"digest was not forwarded in upper case")

    local malformed="Expected 64 hexadecimal digits for --"..name
    for _,value in ipairs({digest:sub(2),digest.."0",digest:sub(2).."G",""}) do
        refused(malformed,live,"live-session",flags("Full",value))
    end
    refused(malformed,live,"live-session",flags("Full",true))
    refused("Repeated --"..name,options.unique,{"--"..name.."="..digest,"--"..name.."="..digest})
    refused("Repeated --"..name,options.unique,{"--"..name,digest,"--"..name..":"..digest})
    for _,mode in ipairs({"EarlyMovement","OfflineLocal","H11"}) do
        refused("Explicit --mode=Full required",live,"live-session",flags(mode,digest))
    end
    refused("Explicit --mode=Full required",live,"live-session",flags(nil,digest))
    for _,command in ipairs({"live-compare","live-performance","live-normalize","live-pin-snapshot"}) do
        refused("Unexpected --"..name,options.restrict,command,{[name]=digest},nil,"","log-directory",false)
    end
    refused("Unexpected --"..name,options.check_live,"live-compare",{[name]=digest},"run")

    -- The two independent live-normalize reviews each require a complete option pair.
    local full_review,denial_review="full-display-review-input","review-input"
    local function normalize(selected)
        selected["log-directory"]="closed-logs"
        options.check_live("live-normalize",selected,"closed-run")
    end
    normalize({})
    for _,review in ipairs({full_review,denial_review}) do
        local pin=review.."-sha256"
        normalize({[review]="review.json",[pin]=digest})
        local message="Missing or inapplicable --"..pin
        refused(message,normalize,{[review]="review.json"})
        refused(message,normalize,{[pin]=digest})
    end
    refused("Cannot combine Full display and AddonDenial reviews",normalize,
        {[full_review]="full.json",[full_review.."-sha256"]=digest,
         [denial_review]="denial.json",[denial_review.."-sha256"]=digest})

    -- The admission selector binds the option to the reviewed D29 case.
    local core={is_object=function(value) return type(value)=="table" end}
    local function input(case)
        local pin=string.rep("A",64)
        return {pins={ScenarioSha256=digest,SourceSha256=pin,HookSha256=pin,D29StartupSelection={
            SchemaVersion=1,Case=case,ScenarioSha256=digest,
            MapSha256="49C0AF6B165AACD0A3B114179E892C09DA1BFF6C4115098447DDF4E957395838",
            SourceSha256=pin,HookSha256=pin,ReviewRef="fixture"}}}
    end
    refused("explicit original ordinary Full fixture missing",full.selection,input("FullDisplay"),{},core)
    refused("explicit original ordinary Full fixture missing",full.selection,input("FullDisplay"),
        {[name]=string.rep("B",64)},core)
    refused("addon denial cannot select ordinary per-player display",full.selection,input("AddonDenial"),
        {[name]=digest},core)
    return true
end
