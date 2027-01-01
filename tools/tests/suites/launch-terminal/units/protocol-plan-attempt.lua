function check(ctx, work)
    local opt = {rootdir=ctx.root, anonymous=true}
    local data = import("tools.pipeline.core.data", opt)
    local planner = import("tools.pipeline.domains.daybreak.plan", opt)
    local materialize = import("tools.pipeline.domains.gameplay.plan.materialize", opt)
    local stock = data.read(path.join(ctx.root, "tools/pipeline/domains/gameplay/plan/stock.json"))
    local anchor, source_tick = 2701, 1

    local function plan(mode)
        local root = path.join(work, mode)
        assert(not os.exists(root), "expected a fresh materialization root")
        os.mkdir(root)
        local result, file = planner.make({root=ctx.root, work_dir=root}, {mode=mode}, stock, anchor, source_tick)
        local written = data.read(file)
        assert(materialize.same(result, written), "materialized plan readback changed")
        return written
    end

    local function check_b(plan, attempt)
        local start, stop
        for _, step in ipairs(plan.Steps) do
            if step.Role == "B" and step.Action == "Start" then
                assert(not start, "duplicate B start")
                start = step
            elseif step.Role == "B" and step.Action == "Stop" then
                assert(not stop, "duplicate B stop")
                stop = step
            end
        end
        assert(start and stop and start.Attempt == attempt and stop.Attempt == attempt, "unexpected B lifecycle attempt")
        assert(not start.Script and not start.ScriptSha256, "B must remain passive")
        local signal = assert(plan.Signals["b-first-join"])
        local expected = assert(plan.Expected["b-first-join"])
        assert(signal.Kind == "FirstBaseline" and signal.SourceRole == "B" and signal.ByTick == anchor + 784,
            "B baseline selection changed")
        assert(expected.Attempt == "B:" .. attempt and expected.Xmm == 100 and expected.Owner == "A" and expected.Hits == 1,
            "B baseline expectation does not match the authored attempt/state")
        return signal
    end

    local protocol = plan("Protocol")
    assert(check_b(protocol, 2).Attempt == 2, "Protocol baseline signal must bind B:2")
    assert(protocol.Signals["protocol-refusal"].ByTick == anchor + 784, "Protocol refusal cutoff changed")
    local ordinary = plan("EarlyMovement")
    check_b(ordinary, 1)
    assert(not ordinary.Signals["protocol-refusal"], "ordinary mode acquired a Protocol action")
    assert(protocol.Scripts["A:1"].Sha256 == ordinary.Scripts["A:1"].Sha256, "A authored prefix changed between modes")
    for _, sample in ipairs(stock.Samples) do
        if sample.Id == "b-first-join" then
            assert(sample.Attempt == "B:1", "Protocol modified the shared stock baseline")
            return true
        end
    end
    error("stock B baseline is missing")
end
