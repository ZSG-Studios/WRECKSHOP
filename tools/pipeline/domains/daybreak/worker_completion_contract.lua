-- Focused synthetic contract fixture, not original Windows process evidence.
-- Kept in Worker Recovery's owned lane; public suite integration belongs to TI.
function check(ctx)
    local worker=import("tools.pipeline.domains.daybreak.worker_completion",{rootdir=ctx.root,anonymous=true})
    local function accounting()
        return {accounting_complete=true,started=2,remaining={},held=false,
            cleanup_failed=false,post_stop_job_empty=true}
    end
    local function inspect(host)
        return worker.check_teardown({hostPresent=true,hostAccounting=host})
    end
    local function refuse(host,expected)
        local result=inspect(host)
        assert(result.ok==false,"unconfirmed worker drain accepted")
        for _,message in ipairs(result.errors) do
            if message==expected then return end
        end
        assert(false,"expected worker accounting refusal absent")
    end
    local host=accounting()
    assert(inspect(host).ok)
    host.post_stop_job_empty=nil
    refuse(host,"Host post-stop worker tree emptiness unconfirmed")
    host.post_stop_job_empty=false
    refuse(host,"Host post-stop worker tree emptiness unconfirmed")
    host.post_stop_job_empty=1
    refuse(host,"Host post-stop worker tree emptiness unconfirmed")
    host.post_stop_job_empty="true"
    refuse(host,"Host post-stop worker tree emptiness unconfirmed")
    host=accounting();host.cleanup_failed=true
    refuse(host,"Host worker-tree cleanup unresolved")
    host=accounting();host.accounting_complete=false
    refuse(host,"Host accounting incomplete")
    host=accounting();host.started=1
    refuse(host,"missing observed Host and worker starts")
    host=accounting();host.remaining=nil
    refuse(host,"Host pre-stop worker accounting missing")
    host=accounting();host.held=nil
    refuse(host,"Host pre-stop worker accounting missing")
    -- A failed/cancelled role can have a drained tree, without passing session
    -- completion. The retained pre-stop census must not be rewritten to empty.
    host=accounting();host.remaining={"original-worker"};host.held=true
    host.cancelled=true;host.code=1
    assert(inspect(host).ok and host.remaining[1]=="original-worker" and host.held==true and host.code==1)
    -- Disposal success must never become successful collection. Start with
    -- a valid ordinary evidence set; change only the cancellation disposition.
    local completion={mode="H11",interrupted=false,sessionCancelled=false,executed=true,verified=false,plan={},
        records={Host={pid=10,birthId="100",authority_end={complete=true,stopComplete=true,droppedRecords=0,incompleteTicks=0}},
            A={capture_end={droppedRecords=0,written=1,attempted=1}}},
        finished={Host=true,A=true},closedRoles={Host={code=0,cancelled=false,timed_out=false},
            A={code=0,cancelled=false,timed_out=false}},workerOccurrences={[20]="authority#3"},
        workerEvidence={host={pid=10,birthId="100"},processes={{pid=20,birthId="200",parentPid=10,
            parentBirthId="100",incarnation=1,startedRef="worker#1",exitedRef="worker#2",exitCode=0,
            sourceId="original-process-stream",startSequence=1,exitSequence=2}},
            starts={["20/1"]={kind="workerReady",workerPid=20,incarnation=1,sequence=3,originalRef="authority#3"}},
            stops={["20/1"]={kind="workerShutdown",workerPid=20,incarnation=1,sequence=4,clean=true,originalRef="authority#4"}}}}
    assert(worker.check_completion(completion).ok)
    local function incomplete(expected)
        local result=worker.check_completion(completion)
        assert(not result.ok,"cancelled or incomplete collection accepted")
        for _,message in ipairs(result.errors) do if message==expected then return end end
        assert(false,"expected collection failure absent")
    end
    completion.sessionCancelled=true
    incomplete("original session cancelled")
    completion.sessionCancelled=false
    completion.closedRoles.Host.cancelled=true
    incomplete("original recorded role terminal incomplete: Host")
    completion.closedRoles.Host.cancelled=false
    completion.workerEvidence.processes[1].exitedRef=nil
    incomplete("missing or inconsistent original worker birth/association/clean exit")
    assert(inspect(host).ok,"missing semantic closure must not erase genuine disposal")
    assert(inspect(host).evidencePrerequisitesOnly==true)
    host.post_stop_job_empty=nil
    refuse(host,"Host post-stop worker tree emptiness unconfirmed")
    assert(worker.check_teardown({hostPresent=false}).ok)

    -- L17 failed at connect-ready-B, then all owned jobs were cancelled and
    -- independently observed empty. Its worker had Ready but no Shutdown/exit.
    -- This is valid failed-run disposal, never a completed worker collection.
    local cancelled=accounting()
    cancelled.started=29;cancelled.remaining={"conhost","wreckshop","wreckshop-worker"}
    cancelled.held=true;cancelled.cancelled=true;cancelled.code=1
    local release={collectionVerified=false,hostPresent=true,hostAccounting=cancelled,
        mode="EarlyMovement",workerStarts=completion.workerEvidence.starts,workerStops={}}
    local disposed=worker.check_release(release)
    assert(disposed.ok and disposed.disposalOnly and not disposed.collectionComplete and not disposed.semanticClosureVerified)
    assert(cancelled.code==1 and cancelled.cancelled and cancelled.held and #cancelled.remaining==3)
    for _ in pairs(release.workerStops) do assert(false,"disposal invented worker shutdown") end
    -- The same missing lifecycle still refuses a verified successful collection.
    release.collectionVerified=true
    assert(not worker.check_release(release).ok,"empty job replaced semantic worker completion")
    cancelled.cancelled=false;cancelled.code=0
    release.workerStops=completion.workerEvidence.stops
    local clean=worker.check_release(release)
    assert(clean.ok and not clean.disposalOnly and clean.semanticClosureVerified and not clean.collectionComplete)
    release.workerStops={};release.mode="Full";release.qualifiedInterruptions={["20/1"]=true}
    assert(worker.check_release(release).ok,"qualified Full interruption refused")
    release.mode="EarlyMovement"
    assert(not worker.check_release(release).ok,"Full qualification leaked into ordinary mode")
    release.mode="Full";release.qualifiedInterruptions["20/1"]="true"
    assert(not worker.check_release(release).ok,"truthy Full qualification accepted")
    release.qualifiedInterruptions={};release.mode="EarlyMovement"
    local original_stop=completion.workerEvidence.stops["20/1"]
    release.workerStops={["20/1"]={kind="workerShutdown",workerPid=20,incarnation=1,
        sequence=3,clean=true,originalRef="authority#4"}}
    assert(not worker.check_release(release).ok,"equal shutdown sequence accepted")
    release.workerStops["20/1"].sequence=4;release.workerStops["20/1"].workerPid=21
    assert(not worker.check_release(release).ok,"wrong shutdown identity accepted")
    release.workerStops["20/1"]=original_stop
    assert(worker.check_release(release).ok,"valid clean shutdown changed")
    -- Decode actual wide numeric tokens rather than narrowing or constructing
    -- surrogate rows. Separate codecs must retain the same decimal identity.
    local opt={rootdir=ctx.root,anonymous=true}
    local identity=import("tools.pipeline.domains.gameplay.session.identity",opt)
    local core=import("tools.pipeline.core.data",opt)
    local data=identity.codec(path.join(ctx.root,"tools/pipeline/domains/gameplay"),core)
    local other=identity.codec(path.join(ctx.root,"tools/pipeline/domains/gameplay"),core)
    local ready=data.decode('{"kind":"workerReady","workerPid":20,"incarnation":9223372036854775806,"sequence":9007199254740992,"originalRef":"authority#wide-ready"}')
    local stopped=other.decode('{"kind":"workerShutdown","workerPid":20,"incarnation":9223372036854775806,"sequence":9007199254740993,"clean":true,"originalRef":"authority#wide-stop"}')
    local wide_key="20/9223372036854775806"
    release.workerStarts={[wide_key]=ready};release.workerStops={[wide_key]=stopped}
    assert(worker.check_release(release).ok,"lossless wide worker closure refused")
    stopped.incarnation=data.decode('9223372036854775807')
    assert(not worker.check_release(release).ok,"adjacent wide identity accepted")
    stopped.incarnation="9223372036854775806"
    assert(not worker.check_release(release).ok,"string substituted for wide identity")
    stopped.incarnation=ready.incarnation;stopped.sequence=ready.sequence
    assert(not worker.check_release(release).ok,"equal wide sequence accepted")
    stopped.sequence=data.decode('9007199254740991')
    assert(not worker.check_release(release).ok,"earlier wide sequence accepted")
    ready.sequence=data.decode('9223372036854775806');stopped.sequence=data.decode('9223372036854775807')
    assert(worker.check_release(release).ok,"adjacent maximum wide sequences refused")
    for _,invalid in ipairs({"9223372036854775806",9007199254740992,0,-1,1.5,
            {[false]="9223372036854775808"},{[false]="01"}}) do
        stopped.incarnation=invalid
        assert(not worker.check_release(release).ok,"invalid lossless identity accepted")
    end
    stopped.incarnation=ready.incarnation;stopped.workerPid=data.decode('9223372036854775806')
    assert(not worker.check_release(release).ok,"wrong wide worker PID accepted")
    stopped.workerPid=20
    release.mode="Full";release.workerStops={};release.qualifiedInterruptions={[wide_key]=true}
    assert(worker.check_release(release).ok,"qualified wide Full interruption refused")
    release.mode="EarlyMovement"
    assert(not worker.check_release(release).ok,"wide Full qualification leaked into ordinary mode")
    release.workerStarts=completion.workerEvidence.starts;release.workerStops=completion.workerEvidence.stops
    release.qualifiedInterruptions={}
    release.collectionVerified=false
    cancelled.cancelled=true;cancelled.code=1
    for _,value in ipairs({false,1,"true"}) do
        cancelled.post_stop_job_empty=value
        assert(not worker.check_release(release).ok,"unconfirmed disposal accepted")
    end
    cancelled.post_stop_job_empty=nil
    assert(not worker.check_release(release).ok,"missing disposal observation accepted")
    cancelled.post_stop_job_empty=true;cancelled.cleanup_failed=true
    assert(not worker.check_release(release).ok,"cleanup failure accepted")
    cancelled.cleanup_failed=false;cancelled.accounting_complete=false
    assert(not worker.check_release(release).ok,"incomplete accounting accepted")
    cancelled.accounting_complete=true;release.collectionVerified=nil
    assert(not worker.check_release(release).ok,"unknown collection disposition accepted")
    release.collectionVerified=false;cancelled.started=1
    assert(not worker.check_release(release).ok,"known worker reconciled with Host-only accounting")
    release.hostPresent=false
    assert(not worker.check_release(release).ok,"known worker reconciled with absent Host")
    release.workerStarts={};release.workerStops={}
    assert(worker.check_release(release).ok,"genuine Hostless disposal refused")
    release.hostPresent=true
    assert(worker.check_release(release).ok,"failed pre-worker Host disposal refused")
    release.collectionVerified=true
    assert(not worker.check_release(release).ok,"successful teardown accepted no worker start")
    return true
end
