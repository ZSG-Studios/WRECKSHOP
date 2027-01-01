-- Offline: the WS-169 opt-in adds two Host arguments and a profiles file naming
-- players 1 and 2 "Alex", and refuses any other selection. No process is started.
-- Without the function the first call fails.
function check(ctx)
    local opt={rootdir=ctx.root,anonymous=true}
    local pcall=import("lib.lua.pcall",{anonymous=true})
    local json=import("core.base.json",{anonymous=true})
    local launch=import("tools.pipeline.domains.daybreak.launch",opt)
    local work=path.join(ctx.root,".data","tmp","same-name-"..hash.uuid4():gsub("-",""))
    os.mkdir(work)
    local record={}

    assert(#launch.same_name_arguments(nil,true,work,record)==0 and not record.requestedProfilesSha256 and
        not os.exists(path.join(work,"requested-profiles.json")),"unselected run changed")
    for _,refusal in ipairs({{"0",true},{"1",false}}) do
        local ok,cause=pcall(launch.same_name_arguments,refusal[1],refusal[2],work,record)
        assert(not ok and tostring(cause):find("invalid ordinary diagnostic opt%-in"),"selection was not refused")
    end

    local argv=launch.same_name_arguments("1",true,work,record)
    local file=path.join(work,"requested-profiles.json")
    assert(#argv==2 and argv[1]=="--requested-profiles" and argv[2]==file,"Host arguments differ")
    local document=json.decode(io.readfile(file,{encoding="binary"}))
    assert(document.SchemaVersion==1 and #document.Profiles==2,"profiles document differs")
    for player,profile in ipairs(document.Profiles) do
        assert(profile.PlayerId==player and profile.RequestedDisplayName=="Alex","profile differs")
    end
    assert(record.requestedProfilesSha256==hash.sha256(file):upper(),"profiles hash not recorded")

    local ok,cause=pcall(launch.same_name_arguments,"1",true,work,record)
    assert(not ok and tostring(cause):find("original role output already exists"),"existing file was replaced")
    os.rm(work)
    return true
end
