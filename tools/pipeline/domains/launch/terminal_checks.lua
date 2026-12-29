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

local function test_teardown(status,spec)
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
    local function release_case(accepted,report,first,expected)
        local context,count = {},0
        local final = status.teardown(first,{},{},function()
            return status.release_session(context,function()
                count = count + 1
                context.daybreak_release_result = report
                return accepted
            end)
        end)
        assert(count == 1 and final.failure == expected and final.released == (expected == nil),
            "Session release disagrees with its original cleanup report")
    end
    local failure = "Reviewed image lease disposal failed for session roles"
    release_case(true,nil,nil,nil)
    release_case(true,{complete=true,failures={}},nil,nil)
    release_case(false,{complete=true,failures={}},nil,failure)
    release_case(true,{complete=false,failures={}},nil,failure)
    release_case(true,{complete=true,failures={"original worker closure remains unconfirmed"}},
        "primary failure","primary failure; " .. failure)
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

function check(ctx,row,spec,work)
    local status = import("tools.pipeline.domains.launch.status",{rootdir=ctx.root,anonymous=true})
    if row.id == "startup-stop-preserves-failure" then
        test_startup(status,spec)
        local checks = import("tools.pipeline.domains.launch.role_checks",{rootdir=ctx.root,anonymous=true})
        checks.verify(ctx,spec,work)
    elseif spec.publication then test_publication(status,spec)
    else test_teardown(status,spec) end
    return true
end
