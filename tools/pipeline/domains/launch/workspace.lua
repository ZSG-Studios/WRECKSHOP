-- core.slot and Build own admission, begin/finish and the shared cancellation
-- callback. Launch accepts their existing step, never a new reservation.
local maps = import("maps",{rootdir=os.scriptdir(),anonymous=true})

local function beneath(base, dir)
    local relative = path.relative(dir,base):gsub("\\","/")
    assert(path.is_absolute(dir) and not path.is_absolute(relative) and relative ~= "." and
           relative ~= ".." and not relative:find("^%.%./"), "Launch output outside validation workspace")
    local current = base
    for part in relative:gmatch("[^/]+") do
        current = path.join(current,part)
        assert(not os.islink(current),"Linked validation launch output")
    end
    assert(current == dir,"Noncanonical validation launch output")
end

function selected(ctx)
    local slot, job = os.getenv("WRECKSHOP_VALIDATION_SLOT"), os.getenv("WRECKSHOP_VALIDATION_JOB")
    local root, step = os.getenv("WRECKSHOP_VALIDATION_DATA"), os.getenv("WRECKSHOP_VALIDATION_STEP")
    if not (slot or job or root or step or ctx.slot or ctx.data_root) then return false end
    assert(slot and slot == ctx.slot and job and job == ctx.job and step and #step == 64 and
           step:match("^[A-F0-9]+$") and root == ctx.data_root and
           root == path.join(ctx.root,".data/tmp/validation-" .. slot) and
           ctx.slot_driver and ctx.slot_driver.task == "ws-slot" and ctx.slot_driver.isolated == true and
           ctx.offline == true and ctx.cancelled and ctx.cancelled() == false,
           "Missing or inactive validation launch step")
    local work = ctx.work_dir
    if ctx.command == "startup" then
        assert(ctx.name == "launch-startup" and ctx.subject == "blank" and ctx.scope == "suite" and
               ctx.run_id and work == path.join(root,"testing/experiences/blank/startup",ctx.run_id,ctx.name),
               "Expected the admitted blank startup claim")
    else
        assert(ctx.command == "catalog" and path.directory(work) == path.join(root,"testing/catalog"),
               "Expected the admitted catalog workspace")
    end
    assert(maps.empty(ctx.inputs),"Isolated launch does not accept external inputs")
    assert(os.isdir(work) and not os.islink(root), "Missing or linked validation launch workspace")
    beneath(root,work)
    return true
end

function environment(ctx,e)
    local vars = e.envs
    assert(e.slot == ctx.slot and e.command == ctx.command and e.data == ctx.data_root and
           vars.WRECKSHOP_VALIDATION_SLOT == ctx.slot and vars.WRECKSHOP_VALIDATION_JOB == ctx.job and
           vars.WRECKSHOP_VALIDATION_DATA == e.data and vars.WRECKSHOP_VALIDATION_STEP == os.getenv("WRECKSHOP_VALIDATION_STEP") and
           vars.CARGO_TARGET_DIR == e.output and vars.CARGO_HOME == e.cargo_home and
           vars.TEMP == e.temp and vars.TMP == e.temp and vars.TMPDIR == e.temp,
           "Wrong Build environment for validation launch")
    for _,dir in ipairs({e.output,e.cargo_home,e.temp,e.rust}) do beneath(e.data,dir) end
end

function child(ctx,e,request)
    beneath(ctx.work_dir,request.dir)
    assert(not request.envs,"Validation launch cannot override the scoped environment")
    if ctx.command == "catalog" then
        assert(request.dir == path.join(ctx.work_dir,"catalog") and request.cwd == ctx.root and
               request.argv[1] == e.cargo and request.argv[2] == "run", "Wrong isolated catalog process")
    elseif request.preparation then
        local operation = request.preparation
        assert((operation == "build" or operation == "tree") and request.cwd == ctx.root and
               request.dir == path.join(ctx.work_dir,"client-build",operation) and request.argv[1] == e.cargo and
               request.argv[2] == operation and request.argv[3] == "--locked" and request.argv[4] == "--offline" and
               request.argv[5] == "-p" and request.argv[6] == "wreckshop", "Wrong isolated startup preparation")
    else
        assert(path.directory(path.directory(request.dir)) == ctx.work_dir and path.filename(request.dir) == "process" and
               (request.control or request.argv[1] == path.join(ctx.work_dir,"client-build","wreckshop" .. e.exe_suffix)),
               "Wrong isolated startup process")
    end
end
