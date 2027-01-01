-- Real directory-link fixtures only; no operational cleanup or external paths.
local issued = {}
local build = import("domains.build.process", {rootdir = path.join(os.scriptdir(), "../.."), anonymous = true})
local function ordinary(folder)
    local current=folder
    while true do
        assert(os.isdir(current) and not os.islink(current),"fixture ancestor is missing or linked")
        local parent=path.directory(current)
        if parent and parent:match("^%a:$") then parent=parent.."/" end
        if not parent or parent==current then
            assert(current:match("^%a:[/\\]$"),"invalid fixture ancestry root");break
        end
        assert(#parent<#current,"invalid fixture ancestry");current=parent
    end
end
local function paths(case_dir,target,linked)
    assert(os.host()=="windows","invalid junction fixture host")
    for _,value in ipairs({case_dir,target,linked}) do
        assert(type(value)=="string" and path.is_absolute(value) and path.normalize(value)==value and
            not value:find('[%%!&|^<>"\r\n()]'),"unsupported junction fixture path")
        for part in value:gmatch("[^/\\]+") do assert(part~="." and part~="..","nonordinary fixture path") end
    end
    ordinary(case_dir);ordinary(target);ordinary(path.directory(linked))
end
local function relative(case_dir,file)
    local value=path.relative(file,case_dir):gsub("\\","/")
    assert(value~="." and value~="" and not path.is_absolute(value) and
        not value:find("..",1,true),"junction fixture escaped original case")
    return value
end
local function command()
    local key=[[HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows NT\CurrentVersion;SystemRoot]]
    local root=winos.registry_query(key)
    assert(type(root)=="string" and path.is_absolute(root) and root:match("^%a:[/\\]"),"invalid registered Windows directory")
    local system=path.join(root,"System32");local program=path.join(system,"cmd.exe")
    assert(os.isdir(root) and not os.islink(root) and os.isdir(system) and not os.islink(system) and
        os.isfile(program) and not os.islink(program),"Windows command provider unavailable")
    return program
end
local function run_command(argv)
    local program=command()
    build.native_call(function()
        os.runv(program,argv)
        return true
    end)
end
local function current_target(linked,target,reader)
    assert(os.islink(linked) and os.isdir(linked),"issued junction is no longer a directory link")
    assert(type(reader)=="function","missing verified native fixture target reader")
    local observed=reader(linked,target)
    assert(type(observed)=="table" and observed.schemaVersion==1 and type(observed.matches)=="boolean",
        "native fixture target observation unavailable")
    assert(observed.matches,"issued junction target changed")
end
local function relocated(case_dir,record,linked)
    if record.destination~=path.join(case_dir,"tool/linked") or record.target~=path.join(case_dir,"elsewhere") then return false end
    if os.exists(record.destination) or os.islink(record.destination) then return false end
    local relative_path=relative(case_dir,linked)
    local uuid=relative_path:match("^tool%.([%x%-]+)%.partial%.replaced/linked$")
    if not uuid or not uuid:match("^%x%x%x%x%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%x%x%x%x%x%x%x%x$") then return false end
    -- Reconcile the original installer's unique displaced directory, not an
    -- arbitrary same-target sibling or one of several matching backup links.
    local matches=0
    for _,folder in ipairs(os.dirs(path.join(case_dir,"tool.*.partial.replaced"))) do
        local candidate=path.join(folder,"linked")
        if os.islink(candidate) then
            assert(candidate==linked,"conflicting installer junction relocation")
            matches=matches+1
        end
    end
    return matches==1
end
local function make(case_dir,target,linked,reader)
    assert(type(reader)=="function","missing verified native fixture target reader")
    paths(case_dir,target,linked)
    assert(os.isdir(target) and not os.islink(target) and not os.exists(linked) and not os.islink(linked),
        "junction fixture is not fresh")
    local key=case_dir.."\n"..target
    assert(not issued[key],"junction fixture reused")
    -- Keep the attempted original tuple even if creation reports failure; any
    -- later removal still requires an actual real directory link, never a folder.
    issued[key]={destination=linked,target=target,reader=reader}
    run_command({"/D","/V:OFF","/C","mklink","/J",linked,target})
    assert(os.islink(linked) and os.isdir(linked) and os.isdir(target) and not os.islink(target),
        "directory junction was not observed")
    current_target(linked,target,reader)
end
local function remove(case_dir,target,linked,reader)
    paths(case_dir,target,linked)
    local record=assert(issued[case_dir.."\n"..target],"no original junction removal custody")
    assert(record.reader==reader,"junction removal reader differs from original custody")
    assert(record.target==target and (linked==record.destination or relocated(case_dir,record,linked)),
        "junction removal destination differs from issued destination")
    current_target(linked,target,reader)
    -- rmdir without /S removes the junction itself. Never recurse into its target.
    run_command({"/D","/V:OFF","/C","rmdir",linked})
    assert(not os.exists(linked) and not os.islink(linked) and os.isdir(target) and not os.islink(target),
        "junction removal or original target preservation unconfirmed")
    issued[case_dir.."\n"..target]=nil
end
-- Preserve the existing registered contract: exactly these two fixed leaves.
function junction(case_dir,target,linked)
    assert(target==path.join(case_dir,"link-target") and linked==path.join(case_dir,"linked-ancestor"),
        "junction fixture escaped its original case")
    -- Original fixed-leaf fixture: no managed custody and no primary preparation.
    -- The registered callers retain real target witness and guard refusal checks.
    paths(case_dir,target,linked)
    assert(os.isdir(target) and not os.islink(target) and not os.exists(linked) and not os.islink(linked),
        "junction fixture is not fresh")
    run_command({"/D","/V:OFF","/C","mklink","/J",linked,target})
    assert(os.islink(linked) and os.isdir(linked) and os.isdir(target) and not os.islink(target),
        "directory junction was not observed")
end
local function build_pair(case_dir,target,linked,removing)
    local source,destination=relative(case_dir,target),relative(case_dir,linked)
    local exact=source=="elsewhere" and (destination=="tool/lib/linked" or destination=="tool/linked") or
        source=="original" and (destination=="rust" or destination=="rust/lib/rustlib")
    if not exact and removing and source=="elsewhere" and issued[case_dir.."\n"..target] and issued[case_dir.."\n"..target].destination==path.join(case_dir,"tool/linked") then
        local uuid=destination:match("^tool%.([%x%-]+)%.partial%.replaced/linked$")
        exact=uuid and #uuid==36
    end
    assert(exact,"unselected Build directory-link fixture")
end
local function make_selected_build(case_dir,target,linked,reader)
    build_pair(case_dir,target,linked,false);make(case_dir,target,linked,reader)
end
local function remove_selected_build(case_dir,target,linked,reader)
    build_pair(case_dir,target,linked,true);remove(case_dir,target,linked,reader)
end
local function startup_pair(case_dir,target,linked)
    assert(target==case_dir.."-target" and linked==path.join(case_dir,"experiences/blank"),
        "unselected Startup directory-link fixture")
    assert(path.directory(target)==path.directory(case_dir),"startup target is not original case sibling")
end
local function make_selected_startup(case_dir,target,linked,reader)
    startup_pair(case_dir,target,linked);make(case_dir,target,linked,reader)
end
local function remove_selected_startup(case_dir,target,linked,reader)
    startup_pair(case_dir,target,linked);remove(case_dir,target,linked,reader)
end

-- Retain this exact facade from creation through relocation and cleanup.
-- There is no module-global reader to replace on repeated anonymous imports.
function with_target_reader(reader)
    assert(type(reader)=="function","missing verified native fixture target reader")
    return {
        build_target_junction=function(case_dir,target,linked) return make_selected_build(case_dir,target,linked,reader) end,
        remove_build_target_junction=function(case_dir,target,linked) return remove_selected_build(case_dir,target,linked,reader) end,
        startup_package_junction=function(case_dir,target,linked) return make_selected_startup(case_dir,target,linked,reader) end,
        remove_startup_package_junction=function(case_dir,target,linked) return remove_selected_startup(case_dir,target,linked,reader) end
    }
end
