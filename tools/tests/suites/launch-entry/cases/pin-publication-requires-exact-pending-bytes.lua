local binary = {encoding="binary"}

function check(ctx, row, spec, work)
    assert(row.id == "pin-publication-requires-exact-pending-bytes" and spec.kind == "native-pin-publication"
           and ctx.offline == true and ctx.host == ctx.target and ctx.host_arch == ctx.target_arch
           and not ctx.slot and not os.getenv("WRECKSHOP_VALIDATION_SLOT"),
           "Expected the primary offline native pin publication case")
    local opts = {rootdir=ctx.root,anonymous=true}
    local data = import("tools.pipeline.core.data",opts)
    local pins = import("tools.pipeline.domains.launch.pins",opts)
    local process = import("tools.pipeline.domains.launch.process",opts)
    local job = table.copy(ctx)
    job.work_dir,job.launch_record,job._launch_environment = work,{processes=data.array()},nil
    local root = path.join(work,"fixture")
    local run = path.join(root,".data/testing/experiences/movement/multiplayer/2026-12-30_00-00-00-pin-case")
    local stage = path.join(run,"stage","stage.json")
    local output = path.join(run,"live.pins.json")
    local function absent(file)
        assert(not os.exists(file) and not os.islink(file),"Expected a fresh publication path")
    end
    local function verify_file(file, bytes, sha)
        local actual = pins.file_identity(file)
        assert(actual.sha256 == sha and actual.length == #bytes and io.readfile(file,binary) == bytes,
               "Native pin publication bytes differ")
    end
    local function fixture_file(file, bytes, sha)
        os.mkdir(path.directory(file))
        absent(file)
        io.writefile(file,bytes,binary)
        verify_file(file,bytes,sha)
    end

    assert(spec.originalSha256 ~= spec.changedSha256 and spec.refusalExit == 2,
           "Expected separate positive and negative native inputs")
    fixture_file(stage,spec.stage,spec.stageSha256)
    absent(output)
    local helper = process.prepare(job)
    local helper_sha = pins.file_identity(helper).sha256
    local observations = data.array()

    local function publish(label, bytes, actual_sha, expected_sha, expected_code, stderr)
        local pending = path.join(root,".data/validation/launch",label,"pending-pins.json")
        fixture_file(pending,bytes,actual_sha)
        local dir = path.join(work,label)
        local handle = process.start(job,{argv={helper,"publish-pins",pending,run,expected_sha},
            cwd=root,dir=dir,timeout_ms=30000,allow_failure=true,verify=function ()
                assert(pins.file_identity(helper).sha256 == helper_sha,"Native pin helper changed")
                verify_file(stage,spec.stage,spec.stageSha256)
                verify_file(pending,bytes,actual_sha)
            end})
        local terminal = handle.finish()
        local attempt = handle.attempt
        local exit_path = path.join(dir,"exit.json")
        local exit_sha = pins.file_identity(exit_path).sha256
        local exit = data.read(exit_path)
        assert(pins.file_identity(exit_path).sha256 == exit_sha and exit.schema == 1
               and exit.pid == terminal.pid and exit.capture == attempt.capture and exit.code == expected_code
               and terminal.code == expected_code and attempt.outer == (expected_code == 0 and 0 or 1)
               and attempt.closed == true and attempt.cleanup_failed == false and terminal.stdout == ""
               and terminal.stderr:trim() == stderr,
               "Different original native pin publication result")
        local terminal_sha = pins.file_identity(path.join(dir,"terminal.json")).sha256
        assert(terminal_sha == attempt.terminal_sha256:upper(),"Native terminal changed")
        verify_file(pending,bytes,actual_sha)
        table.insert(observations,{case=label,nativeExit=exit.code,supervisorExit=attempt.outer,pid=exit.pid,
            capture=exit.capture,exitSha256=exit_sha,
            terminalSha256=terminal_sha,
            pendingSha256=actual_sha,expectedSha256=expected_sha})
    end

    publish("changed-pending",spec.changed,spec.changedSha256,spec.originalSha256,spec.refusalExit,
            "launch observation unavailable (Other)")
    absent(output)
    publish("exact-pending",spec.original,spec.originalSha256,spec.originalSha256,0,"")
    verify_file(output,spec.original,spec.originalSha256)
    publish("existing-output",spec.changed,spec.changedSha256,spec.changedSha256,spec.refusalExit,
            "launch observation unavailable (AlreadyExists)")
    verify_file(output,spec.original,spec.originalSha256)
    verify_file(stage,spec.stage,spec.stageSha256)
    return {result="pass",nativePublisherSha256=helper_sha,stageSha256=spec.stageSha256,
            publishedSha256=spec.originalSha256,attempts=observations}
end
