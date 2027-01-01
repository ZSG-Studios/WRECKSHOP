-- Portable consumer for live-gameplay-review. Only independently pinned,
-- already-closed sources enter this route. It never launches a session.
local messages={
    draft="Drafts pending independent review",
    extract="Extracted pair pending independent review",
    compare="Both closed gameplay legs compared"
}

local function arguments(ctx)
    assert(ctx.command=="live-gameplay-review" and ctx.offline==true,
        "closed gameplay review requires live-gameplay-review --offline")
    local args=ctx.args
    assert(#args==3 and messages[args[1]],"expected draft, extract or compare and both review pins")
    local flags={}
    for i=2,3 do
        local name,value=args[i]:match("^%-%-([a-z0-9%-]+)=(.+)$")
        assert((name=="review-input" or name=="review-input-sha256") and not flags[name],
            "expected --review-input and --review-input-sha256")
        flags[name]=value
    end
    return args[1],{Path=path.absolute(flags["review-input"],ctx.root),Sha256=flags["review-input-sha256"]}
end

local function readers(ctx)
    local opt={rootdir=path.join(ctx.root,"tools/pipeline/domains/gameplay"),anonymous=true}
    local p={live=true,pins={},code={},json=import("core.base.json",{anonymous=true}),
        bytes=import("core.base.bytes",{anonymous=true}),
        data=import("data",{rootdir=path.join(ctx.root,"tools/pipeline/core"),anonymous=true})}
    local backend=path.join(ctx.root,"tools/pipeline/backends",ctx.host)
    p.platform=import("gameplay",{rootdir=backend,anonymous=true})
    local function remember(file)
        assert(os.isfile(file) and not os.islink(file),"missing trial reader "..file)
        p.code[file]=hash.sha256(file)
    end
    remember(path.join(backend,"gameplay.lua"))
    remember(path.join(opt.rootdir,"trial/live.lua"))
    remember(path.join(ctx.root,"tools/pipeline/core/data.lua"))
    remember(path.join(opt.rootdir,"trial/selected_row.lua"))
    for _,name in ipairs({"common","evidence","binding","closed","disk","finish","ledger","workers","projection","pair"}) do
        remember(path.join(opt.rootdir,"trial",name..".lua"))
        p[name]=import("trial."..name,opt)
    end
    p.evidence.init(p)
    return p
end

local function unchanged(p)
    for file,digest in pairs(p.code) do
        assert(not os.islink(file) and hash.sha256(file)==digest,"trial reader changed during review "..file)
    end
    for _,ref in ipairs(p.pins) do
        assert(os.isfile(ref.Path) and not os.islink(ref.Path) and hash.sha256(ref.Path):upper()==ref.Sha256,
            "closed gameplay source changed during review "..ref.Path)
    end
end

function run(ctx)
    local phase,input=arguments(ctx)
    local p=readers(ctx)
    local folder=path.join(path.directory(input.Path),"paired-"..phase)
    assert(not os.exists(folder) and not os.islink(folder),"require fresh paired review output")
    p.evidence.pin(p,input,"pair review")
    local request=p.evidence.document(p,input)
    assert(request.Phase==phase,"closed review phase differs")
    if phase=="compare" then
        assert(p.data.is_object(request.Pair) and p.common.count(request.Pair)==4,
            "independent four-document review required")
        for _,key in ipairs({"Manifest","References","zero","impaired"}) do
            p.evidence.pin(p,request.Pair[key],"paired "..key,key..".json")
        end
    end
    local docs=p.closed.project(p,request,phase)
    unchanged(p)
    assert(not ctx.cancelled or not ctx.cancelled(),"closed gameplay review cancelled")
    local keys=phase=="draft" and {"zero","impaired"} or {"Manifest","References","zero","impaired"}
    assert(p.data.is_object(docs) and p.common.count(docs)==#keys,"wrong paired review output inventory")
    for _,key in ipairs(keys) do
        assert(p.data.is_object(docs[key]) and p.common.count(docs[key])>0,"empty review document "..key)
    end
    assert(not os.exists(folder) and not os.islink(folder),"preserving existing review output")
    os.mkdir(folder)
    local paths={}
    for _,key in ipairs(keys) do paths[key]=p.evidence.write(p,folder,key,docs[key]) end
    if phase=="compare" then
        -- The replay's hashes protect its readback only. They cannot substitute
        -- for the caller's independently approved four-document set.
        p.closed.reviewed(p,request.Pair,paths)
    end
    unchanged(p)
    for _,key in ipairs(keys) do
        local file=paths[key]
        assert(file.Path==path.join(folder,key..".json") and os.isfile(file.Path) and not os.islink(file.Path)
            and os.filesize(file.Path)>0 and hash.sha256(file.Path):upper()==file.Sha256,
            "missing or changed paired review output "..key)
    end
    assert(not ctx.cancelled or not ctx.cancelled(),"closed gameplay review cancelled")
    print(messages[phase])
    return {phase=phase,paths=paths,result="pass",exitCode=0}
end
