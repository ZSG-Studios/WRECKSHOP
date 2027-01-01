-- One recorded output is read; a hand-made, failed, unbound or edited one is refused.
function run(ctx,work)
    local dir=path.join(ctx.root,"tools/pipeline/domains/gameplay")
    local data=import("data",{rootdir=path.join(ctx.root,"tools/pipeline/core"),anonymous=true})
    data=import("session.identity",{rootdir=dir,anonymous=true}).codec(dir,data)
    local src=import("session.sources",{rootdir=dir,anonymous=true})
    local origin=import("compare.origin",{rootdir=dir,anonymous=true})
    local evidence=import("evidence",{rootdir=path.join(ctx.root,"tools/pipeline/domains/rendering"),anonymous=true})
    local function normalized(file) origin.read(file,src,data,"live-normalize.json","gameplayEvidence") end
    local function recorded(file) origin.read(file,src,data,"full-display-input.json","fullDisplayInput") end
    -- The real route. A refusal comes before the analyzer is built.
    local function display(file)
        local child={root=ctx.root,work_dir=path.join(work,"never"),cancelled=function() return false end}
        evidence.review(child,"full-display",file,hash.sha256(file):upper())
    end
    -- The live-compare reader itself: a refusal comes before it compares anything.
    local function compare(file)
        local child={root=ctx.root,command="live-compare",work_dir=path.join(work,"compare"),launch_record={},
            cancelled=function() return false end}
        import("live",{rootdir=dir,anonymous=true}).run(child,{},file)
    end
    local function attempt(name,leaf,key,read,edit,bare)
        local folder=path.join(work,name)
        os.mkdir(folder)
        local file=path.join(folder,leaf)
        data.write(file,{runId="example-run"})
        local launcher={command="live-normalize",result="pass"}
        launcher[key]={file=leaf,sha256=hash.sha256(file):upper()}
        local receipt={launcher="launcher.json",result="pass",exitCode=0}
        if edit then edit(launcher,receipt) end
        if not bare then
            local manifest=path.join(folder,"launcher.json")
            data.write(manifest,launcher)
            receipt.launcherSha256=receipt.launcherSha256 or hash.sha256(manifest):upper()
            data.write(path.join(folder,"result.json"),receipt)
        end
        local refusal
        try { function() read(file) end,
            catch { function(errors) refusal=tostring(errors) end } }
        return refusal
    end
    local function refused(text,name,...)
        local refusal=attempt(name,...)
        assert(refusal and refusal:find(text,1,true),name..": expected "..text..", observed "..tostring(refusal))
    end
    local function failed(launcher,receipt)
        launcher.result,receipt.result,receipt.exitCode="fail","fail",1
    end
    local trace,traceKey="live-normalize.json","gameplayEvidence"
    local input,inputKey="full-display-input.json","fullDisplayInput"
    assert(attempt("passed",trace,traceKey,normalized)==nil,"a recorded trace was refused")
    refused("Missing launcher record","bare",trace,traceKey,normalized,nil,true)
    refused("The run did not pass.","failed",trace,traceKey,normalized,failed)
    refused("The launcher manifest differs","unbound",trace,traceKey,normalized,function(_,receipt)
        receipt.launcherSha256=string.rep("0",64)
    end)
    refused("The subject differs","edited",trace,traceKey,normalized,function(launcher)
        launcher.gameplayEvidence.sha256=string.rep("0",64)
    end)
    -- A passed run gets through to the checkpoint comparison, which this file cannot satisfy.
    refused("incomplete gameplay checkpoint set","reader-passed",trace,traceKey,compare)
    refused("Missing launcher record","reader-bare",trace,traceKey,compare,nil,true)
    refused("The run did not pass.","reader-failed",trace,traceKey,compare,failed)
    assert(attempt("display",input,inputKey,recorded)==nil,"a recorded display input was refused")
    refused("Missing launcher record","display-bare",input,inputKey,display,nil,true)
    refused("The run did not pass.","display-failed",input,inputKey,display,failed)
    return true
end
