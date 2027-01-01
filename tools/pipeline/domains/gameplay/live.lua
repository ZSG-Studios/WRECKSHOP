-- The Launch router owns command admission and the outer process receipt. This
-- adapter publishes only the specific reviewed payload for the selected route.
local function contact_review(ctx,flags,directory,contact,src,data,dir,observed,observationPin)
    local file=path.absolute(flags["review-input"],ctx.root)
    local raw,pin=src.read(file,flags["review-input-sha256"]:upper())
    local request=data.decode(raw,"independent contact review")
    assert(data.is_object(request) and request.RunId==contact.RunId and request.SessionId==contact.SessionId and
        data.is_object(request.ReadReview) and not ctx.cancelled(),"missing independent contact reviews")
    local closed=import("contact.review",{rootdir=dir,anonymous=true})
        .verify(ctx,request,contact,directory,src,data,dir)
    assert(data.is_object(closed) and closed.Result=="pass" and closed.Scope==contact.Scope and
        closed.RunId==contact.RunId and closed.SessionId==contact.SessionId and
        src.pin(closed.EvidenceSha256) and not ctx.cancelled(),"incomplete independent contact closure")
    local reads=import("contact_review",{rootdir=path.join(dir,"../daybreak"),anonymous=true})
        .verify(ctx,request.ReadReview,contact,directory,src,data,dir)
    assert(data.is_object(reads) and reads.Result=="pass" and reads.RunId==contact.RunId and
        reads.SessionId==contact.SessionId and src.pin(reads.EvidenceSha256) and
        reads.EvidenceSha256~=closed.EvidenceSha256 and not ctx.cancelled(),
        "incomplete independent contact read comparison")
    src.read(file,pin)
    src.read(observed,observationPin)
    -- The public projection never changes verdict. Only this separate result
    -- joins the two independent comparisons to the original pinned collection.
    return {Mode=contact.Mode,Scope=contact.Scope,RunId=contact.RunId,SessionId=contact.SessionId,
        Result="pass",EvidenceLayer="independent-contact-comparison",Sources=contact.Sources,
        PublicObservationsSha256=observationPin,ReviewInputSha256=pin,
        ClosureEvidenceSha256=closed.EvidenceSha256,ReadEvidenceSha256=reads.EvidenceSha256,
        ContactImages=contact.ContactImages}
end

-- An extra file for live-rendering-review, written after the checkpoint
-- comparison. A failure is recorded under its own reason and changes no result.
local function display_input(ctx,flags,closed,src,dir)
    local identity=import("session.identity",{rootdir=dir,anonymous=true})
    local producer=import("full_display_input",{rootdir=path.join(dir,"../rendering"),anonymous=true})
    local review={path=path.absolute(flags["full-display-review-input"],ctx.root),
        sha256=flags["full-display-review-input-sha256"]}
    ctx.launch_record.fullDisplayInput=producer.record(closed.state,src,identity,closed.completions,review,
        path.join(ctx.work_dir,"full-display-input.json"))
end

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
    local trace,pin,display
    if ctx.command=="live-normalize" then
        local contact=import("contact.normalize",opt).run(ctx,flags,file,src,data,dir)
        if contact then
            assert(contact.Mode=="ContactDenial" and contact.GuestVerdict=="Missing-Daybreak" and
                contact.Physical.GuestVerdict==contact.GuestVerdict and not ctx.cancelled(),
                "incomplete public contact observations")
            -- Keep the public original even on missing or failed independent review.
            local leaf="contact-observations.json"
            local output=path.join(ctx.work_dir,leaf)
            data.write(output,contact)
            local digest=hash.sha256(output):upper()
            assert(src.pin(digest) and not ctx.cancelled(),"missing or cancelled contact observations")
            ctx.launch_record.gameplayEvidence={file=leaf,sha256=digest,mode=contact.Mode,
                guestVerdict=contact.GuestVerdict,comparisonComplete=false}
            if flags["review-input"] then
                return contact_review(ctx,flags,file,contact,src,data,dir,output,digest)
            end
            ctx.launch_failure="ContactDenial public observations only. GuestVerdict=Missing-Daybreak"
            raise("%s",ctx.launch_failure)
        end
        trace,display=import("session.normalize",opt).run(ctx,flags,file,src,data,dir)
        assert(data.is_object(trace),"normalizer returned no evidence")
        if trace.EvidenceLayer=="early-movement-checked-input-observations" then
            return trace
        end
        if flags["review-input"] then
            assert(trace.Result=="pass" and trace.D29Exercise=="AddonDenial" and
                trace.Status=="observed-denial-and-restoration" and trace.Scope=="addon-read-denial" and
                data.is_array(trace.ControlReceipts) and #trace.ControlReceipts==10 and
                src.pin(trace.JournalSha256),"missing separate AddonDenial result")
            return trace
        end
    elseif ctx.command=="live-compare" then
        local raw
        raw,pin=import("compare.origin",opt).read(file,src,data,"live-normalize.json","gameplayEvidence")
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
    if display then display_input(ctx,flags,display,src,dir) end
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
    if ctx.command=="live-normalize" and payload.EvidenceLayer=="independent-contact-comparison" then
        published.mode=payload.Mode
        published.observations=ctx.launch_record.gameplayEvidence
        published.comparisonComplete=true
    end
    if ctx.command=="live-normalize" and payload.EvidenceLayer=="early-movement-checked-input-observations" then
        published.mode=payload.Mode
        published.evidenceLayer=payload.EvidenceLayer
        published.comparisonComplete=false
    end
    if ctx.command=="live-gameplay-review" then
        published.phase=payload.phase
        published.comparisonComplete=payload.comparisonComplete
    end
    ctx.launch_record.gameplayEvidence=published
    print("%s evidence %s %s",ctx.command,file,digest)
    return {result="pass",exitCode=0,command=ctx.command,evidence=file,sha256=digest}
end
