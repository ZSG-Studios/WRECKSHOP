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
    return true
end
