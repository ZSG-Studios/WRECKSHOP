-- Synthetic closed evidence. The real guest replay checks each mutation
-- against unchanged expectations and freshly computed process digests.
function check(ctx,row,work_dir)
    local base = path.join(ctx.root,"tools/pipeline")
    local opts = {rootdir=base,anonymous=true}
    local guests = import("domains.backlog.guests",opts)
    local tools = import("domains.backlog.common",opts)
    local abi = import("domains.verification.discovery.abi",opts)
    local fixture = import("domains.verification.discovery.fixture",opts)
    assert(row.id == "guest-replay-identity" and not ctx.cancelled())
    local expected = {language="csharp",profile="dotnet",worker_sha256=tools.digest("original worker"),
                      program="wreckshop-worker" .. ctx.exe_suffix}
    local expected_stdout = table.concat(abi.lines(),"\n") .. "\n"

    local managed_steps = {"bindings","metadata","headers","reactor.c","network-deny.c","driver.c","runtime.c",
                           "pinvoke.c","stubs.c","synthetic-pthread.c","framework","link","image","check-image",
                           "assemblies","bundle","check-bundle"}

    local function compiler_proofs(dir,logs,scenario)
        local prefix = "managed-" .. tools.digest(path.absolute(path.join(dir,"managed"))):sub(1,16) .. "-"
        local proofs = {}
        for _,step in ipairs(managed_steps) do
            if step ~= "bundle" or scenario ~= "missing-compiler" then
                local label = prefix .. step
                if step == "bundle" and scenario == "foreign-compiler" then
                    label = "managed-foreign-bundle"
                end
                local folder = path.join(path.directory(logs),label)
                local start_time, finished = 100, 101
                if step == "bundle" and scenario == "late-compiler" then finished = 102 end
                if step == "bundle" and scenario == "compiler-start" then start_time = 101 end
                fixture.write(path.join(folder,"stdout.log"),"compiler stdout")
                fixture.write(path.join(folder,"stderr.log"),"")
                tools.write_json(path.join(folder,"command.json"),{program="fixture-compiler"})
                tools.write_json(path.join(folder,"started.json"),{started=true,start_time=start_time})
                tools.write_json(path.join(folder,"exit.json"),
                                 {started=true,start_time=100,finished=finished,exit_code=0,status=0,timed_out=false})
                proofs[label] = tools.process_proof(folder)
            end
        end
        return proofs
    end

    local function replay(name,change)
        local dir = path.join(work_dir,name,"csharp-shared-abi-v2")
        local logs = path.join(work_dir,name,"native-logs","worker-csharp")
        local child = {module=path.join(dir,"managed","dotnet.wasm"),artifact=path.join(dir,"addon.wrkd"),
                       log=path.join(logs,"stdout.log"),started=100,finished=103}
        local command = {program=expected.program,executable_sha256=expected.worker_sha256}
        local args = {"--check-addon","dotnet",child.module,child.artifact}
        local started = {started=true,start_time=101}
        local exit = {started=true,start_time=101,finished=102,exit_code=0,status=0,timed_out=false}
        if change then change(child,command,args,started,exit) end

        fixture.write(child.module,"original module")
        fixture.write(child.artifact,"original payload")
        fixture.write(child.log,expected_stdout)
        fixture.write(path.join(logs,"stderr.log"),"")
        command.argv_sha256 = tools.digest(table.concat(args,"\0"))
        tools.write_json(path.join(logs,"command.json"),command)
        tools.write_json(path.join(logs,"started.json"),started)
        tools.write_json(path.join(logs,"exit.json"),exit)
        child.module_sha256 = tools.sha256(child.module)
        child.artifact_sha256 = tools.sha256(child.artifact)
        child.log_sha256 = tools.sha256(child.log)
        child.process_sha256 = tools.process_proof(logs)
        child.producers = compiler_proofs(dir,logs,name)
        if name == "changed-managed-payload" then
            fixture.write(child.artifact,"different managed payload at the original path")
        end
        return guests.verify_execution(tools,dir,logs,expected,child)
    end

    assert(replay("original") == expected_stdout,"Original worker evidence did not pass")
    local controls = {
        {"worker-program","Recorded worker program differs",function(_,command)
            command.program = "another-worker" .. ctx.exe_suffix
        end},
        {"worker-image","Worker invocation does not match the fixture",function(_,command)
            command.executable_sha256 = tools.digest("another worker")
        end},
        {"module-path","Displaced guest module, payload or worker log",function(child,_command,args)
            child.module = child.module .. ".swapped"
            args[3] = child.module
        end},
        {"payload-path","Displaced guest module, payload or worker log",function(child,_command,args)
            child.artifact = child.artifact .. ".swapped"
            args[4] = child.artifact
        end},
        {"worker-module","Worker invocation does not match the fixture",function(_child,_command,args)
            args[3] = args[3] .. ".swapped"
        end},
        {"worker-payload","Worker invocation does not match the fixture",function(_child,_command,args)
            args[4] = args[4] .. ".swapped"
        end},
        {"arguments","Worker invocation does not match the fixture",function(_child,_command,args)
            args[2] = "luau"
        end},
        {"start","Inconsistent native process result",function(_child,_command,_args,started)
            started.start_time = 100
        end},
        {"preexisting-terminal","Worker start contains terminal metadata",function(_child,_command,_args,started)
            started.finished,started.exit_code,started.status = 102,0,0
        end},
        {"interrupted-terminal","Inconsistent native process result",function(_child,_command,_args,_started,exit)
            exit.interrupted = true
        end}
    }
    for _,control in ipairs(controls) do
        assert(not ctx.cancelled(),"Cancelled guest replay control")
        abi.refuses(function() replay(control[1],control[3]) end,control[2])
    end
    local joined_controls = {
        {"foreign-compiler","Displaced guest compiler proof"},
        {"missing-compiler","Incomplete guest compiler proof"},
        {"late-compiler","Inconsistent native process result"},
        {"compiler-start","Inconsistent native process result"},
        {"changed-managed-payload","Changed guest module or payload"}
    }
    for _,control in ipairs(joined_controls) do
        assert(not ctx.cancelled(),"Cancelled guest replay control")
        abi.refuses(function() replay(control[1]) end,control[2])
    end
    local failed_logs = path.join(work_dir,"failure-evidence")
    local failed_log = path.join(failed_logs,"stdout.log")
    local failed_exit = path.join(failed_logs,"exit.json")
    fixture.write(failed_log,"partial stdout")
    fixture.write(failed_exit,"{malformed")
    local failed = {log=failed_log}
    guests.record_failure(tools,failed_logs,failed,"original worker failure")
    assert(failed.result == "fail" and failed.error == "original worker failure" and
           failed.evidence_errors.worker_exit and failed.exit_code == nil and
           failed.log_sha256 == tools.digest("partial stdout"),"Malformed terminal erased original failure evidence")

    local unreadable_logs = path.join(work_dir,"unreadable-worker-log")
    local unreadable_log = path.join(unreadable_logs,"stdout.log")
    fixture.write(unreadable_log,"partial stdout")
    tools.write_json(path.join(unreadable_logs,"exit.json"),{started=true,exit_code=1,timed_out=false})
    local observed = {log=unreadable_log}
    guests.record_failure({read_json=tools.read_json,sha256=function() raise("fixture worker log read rejected") end},
                          unreadable_logs,observed,"original worker failure")
    assert(observed.result == "fail" and observed.error == "original worker failure" and
           observed.entered and observed.exit_code == 1 and observed.timed_out == false and
           observed.evidence_errors.worker_log and observed.log_sha256 == nil,
           "Unreadable worker log erased available terminal evidence")
    local absent_logs = path.join(work_dir,"absent-worker-log")
    local absent_log = path.join(absent_logs,"stdout.log")
    tools.write_json(path.join(absent_logs,"exit.json"),{started=true,exit_code=1,timed_out=false})
    assert(not os.exists(absent_log) and not os.islink(absent_log),"Worker log absence control is populated")
    local absent = {log=absent_log}
    guests.record_failure({read_json=tools.read_json,sha256=function() raise("absent stream must not be hashed") end},
                          absent_logs,absent,"original worker failure")
    assert(absent.result == "fail" and absent.error == "original worker failure" and
           absent.entered and absent.exit_code == 1 and absent.timed_out == false and
           absent.evidence_errors == nil and absent.log_sha256 == nil,
           "Absent worker log changed the failure or erased valid terminal evidence")
    return true
end
