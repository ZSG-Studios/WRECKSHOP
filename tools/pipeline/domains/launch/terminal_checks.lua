local function test_startup(status, spec)
    assert(#spec.samples == 5, "missing startup teardown controls")
    for _, sample in ipairs(spec.samples) do
        local disposed = 0
        local first = sample[1] ~= "" and sample[1] or nil
        local problem = status.cleanup(first,{
            {reason="startup job stop failed", action=function() if sample[2] == "stop" then raise("stop") end end},
            {reason="startup job disposal failed", action=function()
                disposed = disposed + 1
                if sample[2] == "dispose" then raise("dispose") end
            end}
        })
        assert(disposed == 1 and (problem or "") == sample[3], "startup cleanup lost primary failure")
    end
end

local function test_teardown(status,reason_codes,spec)
    local calls, children = {}, {}
    local function dispose(key,reason,fault)
        return {reason=reason,action=function()
            assert(not calls[key], "duplicate cleanup")
            calls[key] = true
            if fault then raise("disposal failed") end
        end}
    end
    for _, role in ipairs({"Host","A"}) do
        table.insert(children,{role=role,steps={
            dispose(role .. "-out","Could not dispose " .. role .. " log stream",spec.stream and role == "A"),
            dispose(role .. "-err","log close failed"),dispose(role,"process close failed")}})
    end
    local result = status.teardown(nil, children, {dispose("worker","worker failed")}, function()
        if spec.release == "throw" then raise("unavailable") end
        return spec.release
    end)
    assert(result.failure == spec.expected and result.released == spec.released, "wrong release decision")
    local observed = status.cleanup_observation({primary="failed",cleanup_complete=false},
        {complete=false,failures={"original private connection cleanup unresolved","private detail"}})
    assert(observed.preparation == "failed" and observed.preparationCleanup == "unconfirmed" and
        observed.release == "unconfirmed" and observed.unresolved.connection and observed.unresolved.unclassified and
        not observed.unresolved["private detail"],"Lost or unsanitized provider cleanup")
    assert(status.cleanup_observation(nil,nil) == nil and
        status.cleanup_observation(nil,{complete=true,failures={}}).release == "complete",
        "Missing provider cleanup mistaken for an observed clean exit")
    local unavailable = status.cleanup_observation({primary="failed",cleanup_complete=false},nil)
    assert(unavailable.preparation == "failed" and unavailable.preparationCleanup == "unconfirmed" and
           unavailable.release == "unavailable","Lost unavailable provider release after failed preparation")
    local function release_case(accepted,report,first,expected)
        local context,count = {},0
        local final = status.teardown(first,{},{},function()
            return status.release_session(context,function()
                count = count + 1
                context.daybreak_release_result = report
                if accepted == "throw" then raise("private provider detail") end
                return accepted
            end)
        end)
        assert(count == 1 and context.daybreak_release_result == report and final.failure == expected and
            final.released == (expected == first),
            "Session release disagrees with its original cleanup report")
    end
    local failure = "Provider session release remains unconfirmed"
    local generic_failure = "Process or image finalization did not complete"
    local worker_unconfirmed = {complete=false,failures={"original worker closure remains unconfirmed"}}
    assert(reason_codes.code(failure) == "provider-session-release-remains-unconfirmed" and
        reason_codes.code("Worker cleanup incomplete; " .. failure) == "worker-cleanup-incomplete",
        "Provider cleanup reason lost its code or displaced an earlier failure")
    release_case(true,nil,nil,nil)
    release_case(true,{complete=true,failures={}},nil,nil)
    release_case(true,nil,"primary failure","primary failure")
    release_case(false,nil,nil,failure)
    release_case(false,{complete=true,failures={}},nil,failure)
    release_case(true,{complete=false,failures={}},nil,failure)
    release_case(true,{complete=true,failures={"original worker closure remains unconfirmed"}},
        "primary failure","primary failure; " .. failure)
    release_case("throw",worker_unconfirmed,"primary failure; worker cleanup incomplete",
        "primary failure; worker cleanup incomplete; " .. failure)
    release_case("throw",nil,nil,generic_failure)
    release_case("throw",{complete=true,failures={}},nil,generic_failure)
    local finish_called = false
    local incomplete = status.teardown("primary failure",{{role="A",steps={{
        reason="role log did not drain",action=function() return false end}}}},{},function() finish_called=true end)
    assert(finish_called and not incomplete.released and #incomplete.cleaned == 0 and
        incomplete.failure == "primary failure; role log did not drain","unresolved child mistaken for release")
    incomplete = status.teardown(nil,{},{{reason="worker still owned",action=function() return false end}},function() end)
    assert(incomplete.released == false and incomplete.failure == "worker still owned","unresolved worker mistaken for release")

    local primary, disagreement = status.native_failure(0,1,false)
    assert(primary == "exit 1" and disagreement == "supervisor status differs","native failure hid outer status disagreement")
    primary, disagreement = status.native_failure(1,1,false)
    assert(primary == "exit 1" and disagreement == nil,"matching nonzero status reported disagreement")
    assert(table.concat(result.cleaned,"|") == table.concat(spec.cleaned,"|"), "invalid cleanup claim")
    for _, key in ipairs({"Host","A","Host-out","Host-err","A-out","A-err","worker"}) do
        assert(calls[key], "earlier error prevented cleanup of " .. key)
    end
end

local function test_publication(status,spec)
    local manifest, receipt, hashes = 0,0,0
    local function write()
        manifest = manifest + 1
        if spec.publication == "manifest" then raise("manifest unavailable") end
        hashes = hashes + 1
        return string.rep("A",64)
    end
    local function publish(value)
        receipt = receipt + 1
        if spec.publication == "receipt" then raise("receipt unavailable") end
        if spec.publication == "downgrade" then value.result, value.exitCode = "fail",1 end
    end
    local failure, row = status.publish(spec.primary,{},write,publish)
    assert(failure == spec.expected and row.exitCode == spec.code and row.result == (spec.code == 0 and "pass" or "fail"),
           "receipt or primary failure differs")
    assert(row.launcher == "launcher.json" and row.launcherSha256 == (spec.hash == 1 and string.rep("A",64) or nil),
           "incorrect launcher identity")
    assert(row.error == (spec.publication == "manifest" and spec.expected or spec.primary), "wrong receipt cause")
    assert(manifest == 1 and receipt == 1 and hashes == spec.hash, "wrong publication count")
end

local function wide_failure_prefix(ctx, status, spec, work)
    local opts = {rootdir=ctx.root,anonymous=true}
    local core = import("tools.pipeline.core.data",opts)
    local launch = import("tools.pipeline.core.launch",opts)
    local session = import("tools.pipeline.domains.launch.session",opts)
    local identity = import("tools.pipeline.domains.gameplay.session.identity",opts)
    local codec = identity.codec(path.join(ctx.root,"tools/pipeline/domains/gameplay"),core)
    local digits = "9007199254740993"
    local attempt = codec.decode('{"exitObservedQpc":' .. digits ..
        ',"exitQpcHz":10000000,"pid":61,"capture":"original-B","role":"B","attempt":1}')
    local prefix = {result="fail",phase="replacement-start",processes=core.array({attempt}),
                    cleanupMs=0.5,prefixNote=digits,closed=core.array()}
    local state = {work_dir=work,write_prefix=session.prefix_writer(ctx.root,core)}
    local launcher = path.join(work,"launcher.json")
    local receipt_path = path.join(work,"result.json")
    local failure, row = status.publish(spec.primary,prefix,function(record)
        return launch.write_manifest(state,record)
    end,function(receipt) core.write(receipt_path,receipt) end)
    local raw = io.readfile(launcher,{encoding="binary"})
    assert(raw:find('"exitObservedQpc":' .. digits,1,true), "Wide exit counter is not a numeric token")
    local retained = codec.decode(raw,"failed launcher prefix")
    local original = retained.processes[1]
    local receipt = core.read(receipt_path)
    assert(failure == spec.primary and row.error == spec.primary and receipt.error == spec.primary
           and receipt.result == "fail" and receipt.exitCode == 1
           and receipt.launcherSha256 == hash.sha256(launcher):upper() and receipt.sessionId == nil,
           "Wide prefix publication replaced the original result")
    assert(original.exitObservedQpc == attempt.exitObservedQpc and identity.wide(original.exitObservedQpc)
           and identity.decimal(original.exitObservedQpc) == digits and original.exitQpcHz == 10000000
           and original.pid == attempt.pid and original.capture == attempt.capture and retained.prefixNote == digits
           and retained.cleanupMs == codec.decode("0.5") and codec.is_array(retained.closed),
           "Wide prefix publication changed the original observation")
end

function check(ctx,row,spec,work)
    local status = import("tools.pipeline.domains.launch.status",{rootdir=ctx.root,anonymous=true})
    if row.id == "startup-stop-preserves-failure" then
        test_startup(status,spec)
        local checks = import("tools.pipeline.domains.launch.role_checks",{rootdir=ctx.root,anonymous=true})
        checks.verify(ctx,spec,work)
    elseif spec.publication then
        test_publication(status,spec)
        if row.id == "manifest-failure-preserves-primary" then wide_failure_prefix(ctx,status,spec,work) end
    else
        local reason_codes = import("tools.pipeline.domains.launch.reason",{rootdir=ctx.root,anonymous=true})
        test_teardown(status,reason_codes,spec)
    end
    return true
end
