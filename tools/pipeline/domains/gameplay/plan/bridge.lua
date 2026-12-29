-- PK39 owns the files. Both the closed review and the downstream fixture
-- consumer must observe these exact bytes, including all three script pins.
local bytes=import("core.base.bytes",{anonymous=true})
local json=import("core.base.json",{anonymous=true})

local function capture(work,name,raw,expected)
    local file=path.join(work,name)
    assert(not os.exists(file) and not os.islink(file),"preserving prior Full fixture evidence")
    assert(hash.sha256(bytes.new(raw)):upper()==expected,"producer bytes differ for "..name)
    io.writefile(file,raw,{encoding="binary"})
    assert(hash.sha256(file):upper()==expected,"written fixture differs for "..name)
    return file
end

function check(ctx,row,spec,work,dir,f,m,inspect)
    assert(ctx.name=="gameplay-full-plan" and row.id=="closed-review-preserves-script-pins" and
        spec.phase=="bridge" and spec.expect=="pass" and #spec.change==0)
    local data=import("data",{rootdir=path.join(ctx.root,"tools/pipeline/core"),anonymous=true})
    local source=path.join(dir,"annotation.json")
    local original=f.envelope.Plan.OriginalPlan
    local expected=f.envelope.Plan.Expected
    assert(#original.Steps==46 and original.FullDisplay==nil and original.AnchorTick==3000 and #expected==25)
    local count=0
    for _,sample in ipairs(expected) do count=count+#sample.To end
    assert(count==44,"wrong checkpoint inventory")

    -- Preserve the pinned annotation verbatim. Serialize the producer review
    -- once, before either the review reader or the receipt sees it.
    local raw=io.readfile(source,{encoding="binary"})
    f.pin=m.annotation_digest()
    local plan=capture(work,"fixture-plan.json",raw,f.pin)
    f.envelope.Plan.PlanSha256=f.pin
    f.launch.materializedPlanSha256,f.closedPin=f.pin,f.pin
    local issued=json.encode(f.envelope,{pure=true,orderkeys=true})
    f.external=hash.sha256(bytes.new(issued)):upper()
    local review=capture(work,"fixture-review.json",issued,f.external)

    f.producer={plan=plan,review=review}
    -- The reader consumes the same files Launch will open. Bind those reads
    -- to their original pins on both sides of intake.
    f.annotation,f.envelope=data.read(plan),data.read(review)
    assert(not os.islink(plan) and not os.islink(review) and hash.sha256(plan):upper()==f.pin
        and hash.sha256(review):upper()==f.external,"changed Full fixture during intake")
    assert(m.same(f.envelope.Plan.OriginalPlan,original) and m.same(f.envelope.Plan.Expected,expected)
        and f.envelope.Application.Request.mode=="Full","closed Full intake differs from producer")
    local outcome=inspect()
    assert(outcome==spec.expect,"Full bridge verdict differs")
    local scripts={}
    for _,key in ipairs({"A:1","B:1","B:2"}) do
        local ref=f.receipt.Scripts[key]
        local file=path.join(work,ref.Role..".txt")
        local input=f.envelope.Plan.OriginalPlan.Scripts[key]
        assert(os.isfile(file) and not os.islink(file) and hash.sha256(file):upper()==ref.Sha256
            and input.Path==ref.Path and input.Sha256==ref.Sha256 and m.same(f.annotation.Scripts[key],input),
            "changed original script reference "..key)
        scripts[key]={file=ref.Role..".txt",sha256=ref.Sha256}
    end
    local requests=f.annotation.FullDisplay.Requests
    assert(#requests==3 and requests[1].WakeTick==4240 and requests[2].WakeTick==4320 and requests[3].WakeTick==4400)
    assert(not ctx.cancelled() and hash.sha256(source):upper()==f.pin and hash.sha256(plan):upper()==f.pin
        and hash.sha256(review):upper()==f.external,"cancelled or changed Full bridge input")
    data.write(path.join(work,"observed.json"),{suite=ctx.name,scope=ctx.scope,id=row.id,file=row.file,
        layer="offline-fixture",observed=outcome,planSha256=f.pin,reviewSha256=f.external,scripts=scripts})
    return true
end
