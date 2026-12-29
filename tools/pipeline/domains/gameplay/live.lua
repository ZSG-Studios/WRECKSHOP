-- The Launch router owns command admission and the outer process receipt. This
-- adapter publishes only the specific reviewed payload for the selected route.
local function evidence(ctx,flags,subject,src,data,dir)
    local opt={rootdir=dir,anonymous=true}
    if ctx.command=="live-gameplay-review" then
        local done=import("trial.live",opt).run(ctx)
        assert(data.is_object(done) and done.phase==subject and done.result=="pass" and done.exitCode==0 and
            data.is_object(done.paths) and done.paths.zero and done.paths.impaired and
            (subject=="draft" or (done.paths.Manifest and done.paths.References)),
            "paired reader did not finish the selected phase")
        local folder=path.join(path.directory(path.absolute(flags["review-input"],ctx.root)),"paired-"..subject)
        for key,ref in pairs(done.paths) do
            assert((key=="zero" or key=="impaired" or
                (subject~="draft" and (key=="Manifest" or key=="References"))) and
                data.is_object(ref) and ref.Path==path.join(folder,key..".json") and src.pin(ref.Sha256) and
                os.isfile(ref.Path) and not os.islink(ref.Path) and hash.sha256(ref.Path):upper()==ref.Sha256,
                "paired phase output differs from selected review")
        end
        return {phase=subject,paths=done.paths,comparisonComplete=subject=="compare",reviewInputSha256=flags["review-input-sha256"]:upper()}
    end
    if ctx.command=="live-rejoin-review" then
        local file=path.absolute(flags["review-input"],ctx.root)
        local raw,pin=src.read(file,flags["review-input-sha256"]:upper())
        local request=data.decode(raw,"independent rejoin review")
        local review=import("session.review",opt).verify(ctx,subject,request,src,data,dir)
        assert(data.is_object(review) and review.ProofId==subject and review.Result=="pass" and
            review.EvidenceLayer=="independent-rejoin-comparison" and src.pin(review.EvidenceSha256) and
            hash.sha256(file):upper()==pin,"rejoin review incomplete or changed")
        local observed=path.join(ctx.work_dir,"independent-observations.json")
        assert(os.isfile(observed) and not os.islink(observed) and hash.sha256(observed):upper()==review.EvidenceSha256,
            "rejoin observations changed before publication")
        return review
    end
    local file=path.absolute(subject,ctx.root)
    local trace,pin
    if ctx.command=="live-normalize" then
        trace=import("session.normalize",opt).run(ctx,flags,file,src,data,dir)
        assert(data.is_object(trace),"normalizer returned no evidence")
        if flags["review-input"] then
            assert(trace.Result=="pass" and trace.D29Exercise=="AddonDenial" and
                trace.Status=="observed-denial-and-restoration" and trace.Scope=="addon-read-denial" and
                data.is_array(trace.ControlReceipts) and #trace.ControlReceipts==10 and
                src.pin(trace.JournalSha256),"missing separate AddonDenial result")
            return trace
        end
    elseif ctx.command=="live-compare" then
        local raw
        raw,pin=src.read(file)
        trace=data.decode(raw,"normalized gameplay trace")
    else
        raise("unknown gameplay command")
    end
    local checkpointFile=path.join(dir,"compare/checkpoints.json")
    local oraclePin=data.read(path.join(dir,"plan/pins.json")).OracleDigest:upper()
    local expected=data.decode(src.read(checkpointFile,oraclePin),"frozen Full checkpoints")
    assert(data.is_object(trace) and data.is_array(trace.authority) and data.is_array(trace.recipients)
        and #expected==25 and #trace.authority==25 and #trace.recipients==44,"incomplete gameplay checkpoint set")
    local comparison=import("compare.checks",opt).compare(trace,expected)
    if comparison~="pass" then
        -- Preserve the mismatched original projection separately. It must never
        -- occupy the successful output path or become a completed verdict.
        if ctx.command=="live-normalize" then
            data.write(path.join(ctx.work_dir,"unverified-observations.json"),trace)
        end
        raise("%s",comparison or "missing gameplay verdict")
    end
    if pin then
        assert(hash.sha256(file):upper()==pin,"normalized trace changed")
        return {comparison=comparison,traceSha256=pin,authority=25,recipients=44,runId=trace.runId,sessionId=trace.sessionId}
    end
    return trace
end

function run(ctx,flags,subject)
    assert(type(subject)=="string" and subject:match("%S") and not ctx.cancelled(),"missing or cancelled gameplay selection")
    local dir=path.join(ctx.root,"tools/pipeline/domains/gameplay")
    local data=import("data",{rootdir=path.join(ctx.root,"tools/pipeline/core"),anonymous=true})
    data=import("session.identity",{rootdir=dir,anonymous=true}).codec(dir,data)
    local src=import("session.sources",{rootdir=dir,anonymous=true})
    ctx.launch_record.phase="gameplay-evidence"
    local payload=evidence(ctx,flags,subject,src,data,dir)
    assert(data.is_object(payload) and not ctx.cancelled(),"incomplete or cancelled gameplay evidence")
    local present=false
    for _ in pairs(payload) do present=true; break end
    assert(present,"empty gameplay evidence")
    local file=path.join(ctx.work_dir,ctx.command..".json")
    data.write(file,payload)
    local digest=hash.sha256(file):upper()
    assert(src.pin(digest) and not ctx.cancelled(),"missing or cancelled gameplay output")
    -- The outer launcher persists its own record, not the provider return value.
    -- Bind the exact product and original review without publishing caller paths.
    local published={file=ctx.command..".json",sha256=digest}
    local key=flags["review-input"] and "review-input" or
        (flags["full-display-review-input"] and "full-display-review-input")
    if key then
        local request=path.absolute(flags[key],ctx.root)
        local pin=flags[key.."-sha256"]:upper()
        assert(src.pin(pin) and os.isfile(request) and not os.islink(request) and
            hash.sha256(request):upper()==pin,"gameplay review input changed before publication")
        published.reviewInputSha256=pin
    end
    if ctx.command=="live-gameplay-review" then
        published.phase=payload.phase
        published.comparisonComplete=payload.comparisonComplete
    end
    ctx.launch_record.gameplayEvidence=published
    print("%s evidence %s %s",ctx.command,file,digest)
    return {result="pass",exitCode=0,command=ctx.command,evidence=file,sha256=digest}
end
