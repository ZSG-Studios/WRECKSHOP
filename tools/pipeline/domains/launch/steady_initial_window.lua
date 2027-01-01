-- The existing trusted provider selection authorizes only the original A/B Start.
-- Child environment IDs corroborate the descriptor. They never select this mode.
function native_mode(ctx,mode,role,attempt,request,channel)
    local tag = request.steadyInitialWindow
    local client = role == "A" or role == "B"
    local selector = ctx.select_steady_initial_windows
    if not client or selector == nil then
        assert(tag == nil,"Unexpected initial Steady window descriptor")
        return nil
    end
    assert(type(selector) == "function" and ctx.host == "windows" and ctx.target == "windows" and
           ctx.host_arch == "x86_64" and ctx.target_arch == "x86_64" and
           ctx.open_selected_steady_pair == nil and mode == "Steady" and attempt == 1 and channel == nil and
           type(tag) == "table","Initial Steady window requires the selected original Start")
    local fields = {variant=true,run=true,session=true,role=true,attempt=true,identity=true,width=true,height=true}
    for name in pairs(tag) do
        assert(fields[name],"Unexpected initial Steady window field")
    end
    local variant = role == "A" and "OriginalSteadyLeft" or "OriginalSteadyRight"
    local offset = role == "A" and 2 or 3
    local run = tag.run
    local envs,argv = request.envs,request.argv
    assert(type(run) == "number" and run >= 1 and run <= 268435456 and run % 1 == 0 and
           tag.variant == variant and tag.session == run and tag.role == role and tag.attempt == attempt and
           tag.identity == run + offset and tag.width == 1280 and tag.height == 720 and
           type(envs) == "table" and envs.WRECKSHOP_LIVE_RUN_ID == tostring(run) and
           envs.WRECKSHOP_LIVE_SESSION_ID == tostring(run) and
           envs.WRECKSHOP_LIVE_PROCESS_ID == tostring(tag.identity) and
           type(argv) == "table" and argv[2] == "--join" and argv[3] == "movement",
           "Initial Steady window differs from the original Start")
    return string.format("steady-initial-v1:%s:%d:%d:%s:1:%d",variant,run,run,role,tag.identity)
end
