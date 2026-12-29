-- Fetch is explicit. Never merge, rewrite the working tree, or adopt another remote URL.
local sources = {
    {"bevy","engine/bevy","bevyengine/bevy","main"},
    {"bevy-steamworks","engine/bevy_steamworks","HouraiTeahouse/bevy_steamworks","main"},
    {"bevy-replicon","engine/bevy_replicon","simgine/bevy_replicon","master"},
    {"lightyear","engine/lightyear","cBournhonesque/lightyear","main"},
    {"rapier","engine/rapier","dimforge/rapier","master"},
    {"wasmtime","engine/wasmtime","bytecodealliance/wasmtime","main"}
}

function run(ctx,e)
    local function git(...)
        return e.invoke(e,e.git,{"--no-optional-locks",...}):trim()
    end
    local function known(revision)
        local code
        e.invoke(e,e.git,{"rev-parse","--verify","--quiet",revision.."^{commit}"},{allow_one=true,exited=function(status) code=status end})
        return code == 0
    end
    local results = {}
    for _,row in ipairs(sources) do
        local name,dir,repository,branch = row[1],row[2],row[3],row[4]
        if not ctx.subject or ctx.subject == name then
            local function history(folder)
                return git("log","-1","--grep=^git-subtree-dir: " .. folder .. "/*$","--format=%b","HEAD")
            end
            local body = history(dir)
            if body == "" and name == "wasmtime" then
                -- Prior subtree names identify Git trailers only. No path lookup or source fallback.
                local data = import("tools.pipeline.core.data",{rootdir=ctx.root,anonymous=true})
                local provenance = data.read(path.join(ctx.root,"tools/pipeline/domains/build/provenance.json"))
                local names = provenance.wasmtime.previousSubtree
                assert(provenance.schema == 1 and provenance.wasmtime.current == dir and #names == 2
                    and names[1] == "libraries" and names[2] == name,"wrong historic subtree identity")
                body = history(table.concat(names,"/"))
            end
            local pin = ("\n"..body.."\n"):match("\ngit%-subtree%-split: ([a-f0-9]+)\r?\n")
            assert(pin and #pin == 40, "missing subtree history for " .. dir)
            local remote,url = "upstream-"..name,"https://github.com/"..repository..".git"
            if ctx.inputs.Fetch == true then
                if not ("\n"..git("remote").."\n"):find("\n"..remote.."\n",1,true) then
                    git("remote","add","--no-tags","-t",branch,remote,url)
                end
                assert(git("remote","get-url",remote) == url,"unexpected upstream for "..name)
                if not known(pin) then git("fetch","--no-tags","--no-recurse-submodules","--depth=1",remote,pin) end
                git("fetch","--no-tags","--no-recurse-submodules",remote)
            end
            local tip = git("for-each-ref","--format=%(objectname)","refs/remotes/"..remote.."/"..branch)
            local comparison = "No tracking ref"
            if tip == pin then comparison = "Matches pin"
            elseif tip ~= "" then
                comparison = "Different tip, ancestry unverified"
                if known(pin) then
                    local code
                    e.invoke(e,e.git,{"merge-base","--is-ancestor",pin,tip},{allow_one=true,exited=function(status) code=status end})
                    if code == 0 then comparison = "Imported revision is behind" end
                end
            end
            local result = {Path=dir,Pin=pin,Tracking=remote.."/"..branch,Tip=tip,Comparison=comparison,
                            RefSource=ctx.inputs.Fetch and "Fetched" or "Local cache"}
            table.insert(results,result)
            print("%s %s %s %s %s %s",dir,pin,result.Tracking,tip,comparison,result.RefSource)
        end
    end
    assert(#results > 0,"unknown upstream")
    return results
end
